"""Writes Orrery/stars.csv from a clone of frostoven/BSC5P-JSON-XYZ (catalog data: CC BY 4.0).

    python3 -I tools/build-stars.py BSC5P-JSON-XYZ/catalogs Orrery/stars.csv

Then rerun tools/build-constellations.py, which owns the last column (`con`) and appends it after
`kind`. A few catalog rows are not stars; NON_STELLAR is the reviewed list (sources and the audit
behind it: docs/non-stellar-objects.md), DISTANCES corrects the one distance that is plainly
wrong there, and VMAGS replaces the catalog's vmag 0 (its stand-in for "not measured") for those
five with each object's sourced apparent visual magnitude. Everything else is a star at the
catalog's distance and magnitude. EXTRA appends the objects the catalog does not hold at all:
Andromeda's satellite galaxies (#60), at their sourced positions, distances and magnitudes.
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
# Parsecs. The catalog's 166.67 for Andromeda is not the Andromeda Galaxy's distance: M31 is
# 765 kpc (2.50 Mly) away (https://en.wikipedia.org/wiki/Messier_31).
DISTANCES = {'Andromeda': 765000}
# Apparent visual magnitude (V) for the five non-stars, whose catalog vmag 0 means "not
# measured", not magnitude 0. Sources, one per object, in docs/non-stellar-objects.md:
# 47 Tucanae https://en.wikipedia.org/wiki/47_Tucanae, Andromeda (M31)
# https://en.wikipedia.org/wiki/Messier_31, NGC 2281 https://en.wikipedia.org/wiki/NGC_2281,
# M 67 https://en.wikipedia.org/wiki/Messier_67, NGC 2808 https://en.wikipedia.org/wiki/NGC_2808.
VMAGS = {'47 Tuc Cluster': 4.09, 'Andromeda': 3.44, 'NGC 2281': 5.4, 'M 67': 6.1, 'NGC 2808': 6.2}
# Not in the bright-star catalog (#60): name, ra, dec (degrees, J2000), distance (parsecs),
# spectral, vmag, kind. M32 (Messier 32, NGC 221) is 763 kpc away at apparent magnitude (V)
# 8.08, RA 00h 42m 41.8s, Dec +40° 51′ 55″ (https://en.wikipedia.org/wiki/Messier_32); M110
# (Messier 110, NGC 205) is 825 kpc away at magnitude 8.5, RA 00h 40m 22.05s,
# Dec +41° 41′ 07.5″ (https://en.wikipedia.org/wiki/Messier_110). Spectral '~' as the other
# non-stars: no temperature is known or invented. build-constellations.py adds `con` (And).
EXTRA = [
    ['M32', 10.67417, 40.86528, 763000, '~', 8.08, 'galaxy'],
    ['M110', 10.09189, 41.68542, 825000, '~', 8.5, 'galaxy'],
]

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
                         spectra.get(i, {}).get('s', ''), VMAGS.get(name, spectra.get(i, {}).get('b', '')),
                         NON_STELLAR.get(name, 'star')])
    writer.writerows(EXTRA)
