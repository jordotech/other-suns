"""Planet-centred moon positions from JPL Horizons, km, ecliptic J2000 axes."""
import json, time, urllib.parse, urllib.request

CENTERS = {'Earth': 399, 'Mars': 499, 'Jupiter': 599, 'Saturn': 699, 'Uranus': 799, 'Neptune': 899}
# The moons whose positions are fitted and tested: every one with a listed radius around a drawn planet.
MAJOR = [301, 401, 402, 501, 502, 503, 504, 601, 602, 603, 604, 605, 606, 608, 701, 702, 703, 704, 705, 801,
         505, 506, 514, 515, 516, 607, 609, 610, 611, 612, 615, 616, 617, 618, 802, 803, 804, 805, 806, 807, 808]


def vectors(code, parent, **times):
    """[(julian date, (x, y, z))] for either tlist=[jd, ...] or start=jd, stop=jd, step=days."""
    query = dict(format='json', COMMAND=f"'{code}'", CENTER=f"'500@{CENTERS[parent]}'", EPHEM_TYPE='VECTORS',
                 VEC_TABLE="'1'", REF_PLANE='ECLIPTIC', OUT_UNITS="'KM-S'", CSV_FORMAT='YES')
    if 'tlist' in times:
        query.update(TLIST=' '.join(f"'{t}'" for t in times['tlist']), TLIST_TYPE='JD')
    else:
        query.update(START_TIME=f"'JD{times['start']}'", STOP_TIME=f"'JD{times['stop']}'",
                     STEP_SIZE=f"'{max(1, round(times['step'] * 1440))}m'")
    url = 'https://ssd.jpl.nasa.gov/api/horizons.api?' + urllib.parse.urlencode(query)
    for attempt in range(4):
        try:
            with urllib.request.urlopen(url, timeout=90) as response:
                result = json.load(response)['result']
            break
        except OSError:
            if attempt == 3:
                raise
            time.sleep(5 * (attempt + 1))
    if '$$SOE' not in result:
        raise RuntimeError(f'{code}: {result[-400:]}')
    rows = (line.split(',') for line in result.split('$$SOE')[1].split('$$EOE')[0].strip().splitlines())
    return [(float(r[0]), (float(r[2]), float(r[3]), float(r[4]))) for r in rows]
