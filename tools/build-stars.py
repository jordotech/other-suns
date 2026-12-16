"""Writes Orrery/stars.csv from a clone of frostoven/BSC5P-JSON-XYZ (catalog data: CC BY 4.0).

    python3 -I tools/build-stars.py BSC5P-JSON-XYZ/catalogs Orrery/stars.csv
"""
import csv, json, math, sys

source, target = sys.argv[1], sys.argv[2]
load = lambda name: {s['i']: s for s in json.load(open(f'{source}/{name}.json'))}
names, spectra = load('bsc5p_names'), load('bsc5p_spectral_extra')

seen = {}
with open(target, 'w', newline='') as out:
    writer = csv.writer(out, lineterminator='\n')
    writer.writerow(['name', 'ra', 'dec', 'distance', 'spectral', 'vmag'])
    for i, s in load('bsc5p_radec').items():
        proper = [n[5:] for n in names[i]['n'] if n.startswith('NAME ')]
        name = min(proper, key=len) if proper else s['n'].replace('HD', 'HD ', 1)
        seen[name] = seen.get(name, 0) + 1
        if seen[name] > 1:
            name = f'{name} ({seen[name]})'
        # About 100,000 parsecs is the catalog's stand-in for "not measured".
        distance = s['p'] if s['p'] is not None and s['p'] < 99999 else ''
        # 'b' is the apparent visual magnitude; last column, so positional readers of the old five are safe.
        writer.writerow([name, round(math.degrees(s['r']), 5), round(math.degrees(s['d']), 5),
                         distance and round(distance, 2), spectra.get(i, {}).get('s', ''),
                         spectra.get(i, {}).get('b', '')])
