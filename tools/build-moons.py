"""Writes Orrery/moons.csv from JPL Solar System Dynamics' satellite tables (public domain).

    python3 -I tools/build-moons.py Orrery/moons.csv

Fetches the mean-elements, physical-parameters and discovery pages once each,
in order, then joins them. See docs/moon-data-sources.md for why these three,
the join traps, and the citation. Set MOONS_CACHE to a directory holding
elem.html / phys.html / disc.html to rebuild from saved pages instead.
"""
import csv, os, re, sys, urllib.request
from datetime import date
from html.parser import HTMLParser

PAGES = {
    'elem': 'https://ssd.jpl.nasa.gov/sats/elem/',
    'phys': 'https://ssd.jpl.nasa.gov/sats/phys_par/',
    'disc': 'https://ssd.jpl.nasa.gov/sats/discovery.html',
}
AGENT = 'OtherSuns-build-moons/1.0 (jordotech/other-suns; offline data build)'


def fetch(name):
    cache = os.environ.get('MOONS_CACHE')
    if cache and os.path.exists(f'{cache}/{name}.html'):
        return open(f'{cache}/{name}.html', encoding='utf-8').read()
    request = urllib.request.Request(PAGES[name], headers={'User-Agent': AGENT})
    with urllib.request.urlopen(request, timeout=60) as response:
        return response.read().decode('utf-8')


class Tables(HTMLParser):
    """Rows of cells per table, keyed by id or class. JPL's physical-parameters
    table leaves some <td> unclosed, so a new cell or row closes the last one."""

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.tables, self.table, self.row, self.cell = {}, None, None, None

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == 'table':
            self.table = self.tables.setdefault(attrs.get('id') or attrs.get('class', ''), [])
        elif tag == 'tr' and self.table is not None:
            self.close_row()
            self.row = []
        elif tag in ('td', 'th') and self.row is not None:
            self.close_cell()
            self.cell = []

    def handle_endtag(self, tag):
        if tag == 'table':
            self.close_row()
            self.table = None
        elif tag == 'tr':
            self.close_row()
        elif tag in ('td', 'th'):
            self.close_cell()

    def handle_data(self, data):
        if self.cell is not None:
            self.cell.append(data)

    def close_cell(self):
        if self.cell is not None and self.row is not None:
            self.row.append(' '.join(''.join(self.cell).split()))
        self.cell = None

    def close_row(self):
        self.close_cell()
        if self.row:
            self.table.append(self.row)
        self.row = None


def tables(html):
    parser = Tables()
    parser.feed(html)
    return parser.tables


# Mean Elements and Discovery spell two moons differently; join on Discovery's.
ALIASES = {'Magaclite': 'Megaclite', 'Philophrosyn': 'Philophrosyne'}


def key(parent, name):
    """Join key: provisional designations differ in punctuation (S2010_J_1 vs
    S/2010 J1), so strip it; names compare as-is after the aliases above."""
    name = ALIASES.get(name, name)
    if re.fullmatch(r'S[/_ ]?\d{4}[/_ ][A-Z][/_ ]?\d+', name):
        name = re.sub(r'[^0-9A-Z]', '', name[1:])
    return parent, name


def readable(name):
    """S2010_J_1 as people write it: S/2010 J1."""
    match = re.fullmatch(r'S(\d{4})_([A-Z])_(\d+)', name)
    return f'S/{match[1]} {match[2]}{match[3]}' if match else name


# Orbits, deduped by JPL code: Puck is listed under two ephemerides, and the
# later epoch (URA184, 2025) wins over URA182 (2000).
moons = {}
for row in tables(fetch('elem'))['sat_elem']:
    if len(row) < 14 or not row[0].isdigit():
        continue
    _, parent, name, code, _ephemeris, frame, epoch, a, e, omega, anomaly, i, node, period = row[:14]
    moon = dict(parent=parent, name=name, code=int(code), a_km=a, e=e, i_deg=i, node_deg=node,
                omega_deg=omega, mean_anomaly_deg=anomaly, epoch=epoch, frame=frame, period_days=period)
    if code not in moons or epoch > moons[code]['epoch']:
        moons[code] = moon

# Radius by code; only the ~45 largest moons have one, the rest stay empty.
radius = {}
for row in tables(fetch('phys'))['sat_phys_par']:
    if len(row) > 6 and row[2].isdigit():
        radius[int(row[2])] = row[6]

# Discoverer and year, grouped under per-planet headings; Earth is not listed.
discovery, parent = {}, None
for row in tables(fetch('disc'))['sat-discovery table table-bordered table-hover']:
    if len(row) == 1 and (heading := re.match(r'Satellites of (?:Dwarf Planet )?(\w+):', row[0])):
        parent = heading[1]
    elif len(row) == 6 and parent:
        _number, name, provisional, year, discoverer, _refs = row
        entry = dict(name=name or provisional, discoverer=discoverer, year=year, parent=parent)
        for label in (name, provisional):
            if label:
                discovery[key(parent, label)] = entry

unmatched, used = [], set()
for moon in moons.values():
    entry = discovery.get(key(moon['parent'], moon['name']))
    if entry:
        used.add(id(entry))
        moon['name'] = entry['name'] if not entry['name'].startswith('S/') else readable(moon['name'])
        moon['discoverer'], moon['year_discovered'] = entry['discoverer'], entry['year']
    elif moon['parent'] == 'Earth':
        moon['discoverer'] = moon['year_discovered'] = ''  # known since antiquity
    else:
        unmatched.append(f"{moon['parent']}: {moon['name']} (no discovery row)")
    moon['radius_km'] = radius.get(moon['code'], '')

# One recognised Saturnian moon has discovery circumstances but no mean
# elements yet; report it and carry on. Anything else unmatched is a rename
# or a parser break, and the build should fail rather than drop a moon.
orphans = [e for e in discovery.values() if id(e) not in used]
# Each entry is indexed under both name and provisional designation; dedupe.
orphans = list({id(e): e for e in orphans}.values())
for entry in orphans:
    note = f"{entry['parent']}: {entry['name']} (discovery row, no mean elements)"
    if entry['parent'] == 'Saturn' and len(orphans) == 1:
        print(f'tolerated: {note}', file=sys.stderr)
    else:
        unmatched.append(note)
if unmatched:
    sys.exit('unmatched moons:\n  ' + '\n  '.join(sorted(set(unmatched))))

order = ['Earth', 'Mars', 'Jupiter', 'Saturn', 'Uranus', 'Neptune', 'Pluto']
rows = sorted(moons.values(), key=lambda m: (order.index(m['parent']), float(m['a_km'])))
columns = ['parent', 'name', 'code', 'a_km', 'e', 'i_deg', 'node_deg', 'omega_deg',
           'mean_anomaly_deg', 'epoch', 'frame', 'period_days', 'radius_km',
           'discoverer', 'year_discovered']
retrieved = date.today().isoformat()
with open(sys.argv[1], 'w', newline='') as out:
    out.write(f"""# Solar System moons: mean orbital elements, radius where known, discoverer and year.
# NASA/JPL Solar System Dynamics. Data retrieved on {retrieved}. Planetary Satellite
# Mean Elements, Planetary Satellite Physical Parameters, and Planetary Satellite
# Discovery Circumstances. https://ssd.jpl.nasa.gov
# Public domain. Modified: columns selected and joined across the three tables,
# Puck deduplicated to its 2025 ephemeris row, provisional designations respaced.
# Mean elements describe an orbit's shape and orientation; they are not an ephemeris.
# Periods are always positive; i_deg over 90 means the orbit is retrograde.
# Radius is empty for most moons: JPL lists it only for the largest ~45.
# Built by tools/build-moons.py; see docs/moon-data-sources.md. Do not edit by hand.
""")
    writer = csv.writer(out, lineterminator='\n')
    writer.writerow(columns)
    for moon in rows:
        writer.writerow([moon[c] for c in columns])

counts = {p: sum(1 for m in rows if m['parent'] == p) for p in order}
print(f"{len(rows)} moons: " + ', '.join(f'{p} {n}' for p, n in counts.items()))
print(f"{sum(1 for m in rows if m['radius_km'])} with a radius")
