"""Checks tools/build-constellations.py and the files it writes.

    python3 -I tools/test-constellations.py
"""
import csv, gzip, importlib.util, json, math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('build', ROOT / 'tools/build-constellations.py')
build = importlib.util.module_from_spec(spec)
spec.loader.exec_module(build)

rows = {path.name: list(csv.DictReader(path.open())) for path, _, _ in build.CATALOGS}
star = {r['name']: r for r in rows['stars.csv']}
host = {r['hostname']: r for r in rows['planets.csv']}
outlines = json.loads(build.OUTLINES.read_text())

# Each row's tag is what the boundaries say now, so the files are current and a rerun changes nothing.
for name, table in rows.items():
    assert list(table[0])[-1] == 'con', f'{name} has no trailing con column'
    for r in table:
        assert r['con'] == build.constellation(float(r['ra']), float(r['dec'])), f'{name}: {r}'

# Well-known stars. Two sit on a border: Elnath 0.006 degrees inside Taurus's border with Auriga, and Rho Aquilae
# (HD 192425), which proper motion has carried 0.0001 degrees over into Delphinus by J2000.
for name, code in [('Polaris', 'UMi'), ('Polaris Australis', 'Oct'), ('Sirius', 'CMa'), ('Betelgeuse', 'Ori'),
                   ('Vega', 'Lyr'), ('Sirrah', 'And'), ('Elnath', 'Tau'), ('HD 192425', 'Del')]:
    assert star[name]['con'] == code, f"{name} is in {star[name]['con']}, not {code}"
# Hosts in the Kepler field, and Proxima.
for name, code in [('Proxima Cen', 'Cen'), ('Kepler-22', 'Cyg'), ('Kepler-186', 'Cyg'), ('Kepler-452', 'Cyg'),
                   ('Kepler-62', 'Lyr'), ('Kepler-442', 'Lyr'), ('KOI-351', 'Dra')]:
    assert host[name]['con'] == code, f"{name} is in {host[name]['con']}, not {code}"

# All 88, each with a colour, and Serpens as its two halves.
assert [c['code'] for c in outlines] == sorted(build.NAMES)
assert all(c['color'] in build.PALETTE and c['rings'] for c in outlines)
assert [len(c['rings']) for c in outlines if c['code'] == 'Ser'] == [2]
colour = {c['code']: c['color'] for c in outlines}
for code, neighbours in build.NEIGHBOURS.items():
    for n in neighbours:
        assert colour[code] != colour[n], f'{code} and {n} share a border and {colour[code]}'

# The precession: each B1875 corner, taken to J2000, lands on a point the CDS J2000 file (bound_20.dat) lists.
reference = {}
for line in gzip.open(ROOT / 'tools/iau-boundaries/bound_20.dat.gz', 'rt'):
    reference.setdefault(line[24:27].capitalize(), []).append((float(line[0:11]), float(line[12:23])))
gap = lambda ra, dec, r, d: math.hypot(((ra - r + 180) % 360 - 180) * math.cos(math.radians(dec)), dec - d)
worst = max(
    (min(gap(*build.rotate(build.TO_J2000, ra * 15, dec), *p) for p in reference[code.capitalize()]), code, ra, dec)
    for code, ring in build.RINGS for ra, dec in ring)
assert worst[0] < 0.001, f'precessed corner {worst[1:]} is {worst[0]} degrees from the CDS one'
print('ok')
