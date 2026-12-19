"""Writes Orrery/stars.csv from a clone of frostoven/BSC5P-JSON-XYZ (catalog data: CC BY 4.0).

    python3 -I tools/build-stars.py BSC5P-JSON-XYZ/catalogs Orrery/stars.csv

Then rerun tools/build-constellations.py, which owns the last column (`con`) and appends it after
`kind`. A few catalog rows are not stars; NON_STELLAR is the reviewed list (sources and the audit
behind it: docs/non-stellar-objects.md), and DISTANCES corrects the one distance that is plainly
wrong there. Everything else is a star at the catalog's distance.
"""
import csv, json, math, sys

# Reviewed by hand against the sources in docs/non-stellar-objects.md; not guessed from names.
NON_STELLAR = {
    '47 Tuc Cluster': 'globular cluster',
    'Andromeda': 'galaxy',
    'NGC 2281': 'open cluster',
    'M 67': 'open cluster',
    'NGC 2808': 'globular cluster',
}
# Parsecs. The catalog's 166.67 for Andromeda is not the Andromeda Galaxy's distance (~780 kpc).
DISTANCES = {'Andromeda': 780000}

source, target = sys.argv[1], sys.argv[2]
load = lambda name: {s['i']: s for s in json.load(open(f'{source}/{name}.json'))}
names, spectra = load('bsc5p_names'), load('bsc5p_spectral_extra')

seen = {}
with open(target, 'w', newline='') as out:
    writer = csv.writer(out, lineterminator='\n')
    writer.writerow(['name', 'ra', 'dec', 'distance', 'spectral', 'vmag', 'kind'])
    for i, s in load('bsc5p_radec').items():
        proper = [n[5:] for n in names[i]['n'] if n.startswith('NAME ')]
        name = min(proper, key=len) if proper else s['n'].replace('HD', 'HD ', 1)
        seen[name] = seen.get(name, 0) + 1
        if seen[name] > 1:
            name = f'{name} ({seen[name]})'
        # About 100,000 parsecs is the catalog's stand-in for "not measured".
        distance = s['p'] if s['p'] is not None and s['p'] < 99999 else ''
        # 'b' is the apparent visual magnitude; trailing columns, so positional readers of the old five are safe.
        writer.writerow([name, round(math.degrees(s['r']), 5), round(math.degrees(s['d']), 5),
                         DISTANCES.get(name, distance and round(distance, 2)),
                         spectra.get(i, {}).get('s', ''), spectra.get(i, {}).get('b', ''),
                         NON_STELLAR.get(name, 'star')])
