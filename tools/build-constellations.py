"""Tags every star in Orrery/stars.csv and Orrery/planets.csv with its IAU constellation (a trailing `con`
column) and writes Orrery/constellations.json, from the IAU boundaries in tools/iau-boundaries/constbnd.dat.

    python3 -I tools/build-constellations.py

Rerun it after refreshing either CSV. It replaces an existing `con` column, so a second run changes nothing.

The boundaries run along lines of constant right ascension and declination in the B1875.0 frame, so each
J2000 position is precessed to B1875 and tested against them there. The outlines in constellations.json go
the other way: each B1875 edge is cut into steps of at most a degree and precessed to J2000.
"""
import csv, json, math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BOUNDARIES = ROOT / 'tools/iau-boundaries/constbnd.dat'
CATALOGS = [(ROOT / 'Orrery/stars.csv', 'ra', 'dec'), (ROOT / 'Orrery/planets.csv', 'ra', 'dec')]
OUTLINES = ROOT / 'Orrery/constellations.json'

NAMES = {
    'And': 'Andromeda', 'Ant': 'Antlia', 'Aps': 'Apus', 'Aqr': 'Aquarius', 'Aql': 'Aquila', 'Ara': 'Ara',
    'Ari': 'Aries', 'Aur': 'Auriga', 'Boo': 'Boötes', 'Cae': 'Caelum', 'Cam': 'Camelopardalis', 'Cnc': 'Cancer',
    'CVn': 'Canes Venatici', 'CMa': 'Canis Major', 'CMi': 'Canis Minor', 'Cap': 'Capricornus', 'Car': 'Carina',
    'Cas': 'Cassiopeia', 'Cen': 'Centaurus', 'Cep': 'Cepheus', 'Cet': 'Cetus', 'Cha': 'Chamaeleon',
    'Cir': 'Circinus', 'Col': 'Columba', 'Com': 'Coma Berenices', 'CrA': 'Corona Australis',
    'CrB': 'Corona Borealis', 'Crv': 'Corvus', 'Crt': 'Crater', 'Cru': 'Crux', 'Cyg': 'Cygnus',
    'Del': 'Delphinus', 'Dor': 'Dorado', 'Dra': 'Draco', 'Equ': 'Equuleus', 'Eri': 'Eridanus', 'For': 'Fornax',
    'Gem': 'Gemini', 'Gru': 'Grus', 'Her': 'Hercules', 'Hor': 'Horologium', 'Hya': 'Hydra', 'Hyi': 'Hydrus',
    'Ind': 'Indus', 'Lac': 'Lacerta', 'Leo': 'Leo', 'LMi': 'Leo Minor', 'Lep': 'Lepus', 'Lib': 'Libra',
    'Lup': 'Lupus', 'Lyn': 'Lynx', 'Lyr': 'Lyra', 'Men': 'Mensa', 'Mic': 'Microscopium', 'Mon': 'Monoceros',
    'Mus': 'Musca', 'Nor': 'Norma', 'Oct': 'Octans', 'Oph': 'Ophiuchus', 'Ori': 'Orion', 'Pav': 'Pavo',
    'Peg': 'Pegasus', 'Per': 'Perseus', 'Phe': 'Phoenix', 'Pic': 'Pictor', 'Psc': 'Pisces',
    'PsA': 'Piscis Austrinus', 'Pup': 'Puppis', 'Pyx': 'Pyxis', 'Ret': 'Reticulum', 'Sge': 'Sagitta',
    'Sgr': 'Sagittarius', 'Sco': 'Scorpius', 'Scl': 'Sculptor', 'Sct': 'Scutum', 'Ser': 'Serpens',
    'Sex': 'Sextans', 'Tau': 'Taurus', 'Tel': 'Telescopium', 'Tri': 'Triangulum', 'TrA': 'Triangulum Australe',
    'Tuc': 'Tucana', 'UMa': 'Ursa Major', 'UMi': 'Ursa Minor', 'Vel': 'Vela', 'Vir': 'Virgo', 'Vol': 'Volans',
    'Vul': 'Vulpecula',
}
# The app's Midnight Neon colours (starColor in OrreryKit): pink, turquoise, purple and their light companions.
PALETTE = ['#FF2E93', '#19E3D0', '#8B5CF6', '#FF93C6', '#C4B5FD']


def precession(jd):
    """IAU 1976 (Lieske) rotation taking a J2000 unit vector to the mean equator and equinox of `jd`."""
    t = (jd - 2451545.0) / 36525
    arcsec = lambda a, b, c: math.radians((a * t + b * t * t + c * t ** 3) / 3600)
    zeta, z, theta = arcsec(2306.2181, 0.30188, 0.017998), arcsec(2306.2181, 1.09468, 0.018203), \
        arcsec(2004.3109, -0.42665, -0.041833)
    cz, sz, cZ, sZ, ct, st = math.cos(zeta), math.sin(zeta), math.cos(z), math.sin(z), math.cos(theta), math.sin(theta)
    return [[cZ * ct * cz - sZ * sz, -cZ * ct * sz - sZ * cz, -cZ * st],
            [sZ * ct * cz + cZ * sz, -sZ * ct * sz + cZ * cz, -sZ * st],
            [st * cz, -st * sz, ct]]


TO_B1875 = precession(2405889.258550475)  # Besselian epoch 1875.0
TO_J2000 = [list(row) for row in zip(*TO_B1875)]


def rotate(m, ra, dec):
    """(ra, dec) in degrees through rotation m, back to (ra in [0, 360), dec)."""
    a, d = math.radians(ra), math.radians(dec)
    v = (math.cos(d) * math.cos(a), math.cos(d) * math.sin(a), math.sin(d))
    x, y, z = (sum(r[i] * v[i] for i in range(3)) for r in m)
    return math.degrees(math.atan2(y, x)) % 360, math.degrees(math.asin(max(-1, min(1, z))))


def arc(a, b):
    """Signed shorter step in hours from RA a to RA b."""
    return (b - a + 12) % 24 - 12


def load_boundaries():
    """89 closed rings in B1875 as (code, [(ra hours, dec degrees)...]), and each constellation's neighbours.
    A ring starts at a line with no adjacent constellation; Serpens Caput and Cauda (Ser1, Ser2) become Ser.
    The file spells Corona Australis "Cra", so codes are matched to the IAU's spelling regardless of case."""
    iau = {c.upper(): c for c in NAMES} | {'': ''}
    rings, neighbours = [], {}
    for line in BOUNDARIES.read_text().splitlines():
        code, adj = iau[line[19:22].upper()], iau[line[24:27].strip().upper()]
        point = (float(line[0:8]), float(line[9:18]))
        if adj:
            rings[-1][1].append(point)
            if adj != code:
                neighbours.setdefault(code, set()).add(adj)
        else:
            rings.append((code, [point]))
    for code, ring in rings:
        assert ring[0] == ring[-1], f'{code} ring is not closed'
        for (a, d), (b, e) in zip(ring, ring[1:]):
            assert (a == b) != (d == e), f'{code} edge is not along a meridian or a parallel'
            assert abs(arc(a, b)) < 12, f'{code} edge spans half the sky'
    assert set(neighbours) == set(NAMES), 'constellation codes do not match the IAU 88'
    assert all(c in neighbours[n] for c in neighbours for n in neighbours[c]), 'adjacency is not symmetric'
    return rings, neighbours


RINGS, NEIGHBOURS = load_boundaries()


def inside(ring, ra, dec):
    """Point in a B1875 ring, by counting parallels crossed going north. A ring that winds around the north
    pole (Ursa Minor) holds the ray's far end, which flips the count; Octans's south pole needs nothing."""
    crossings = winding = 0
    for (a, d), (b, e) in zip(ring, ring[1:]):
        step = arc(a, b)
        winding += step
        if d == e and d > dec and (ra - (a if step > 0 else b)) % 24 < abs(step):
            crossings += 1
    north_cap = abs(winding) > 12 and sum(d for _, d in ring) > 0
    return (crossings % 2 == 1) != north_cap


def constellation(ra, dec):
    """IAU code of the constellation holding a J2000 position in degrees."""
    ra1875, dec1875 = rotate(TO_B1875, ra, dec)
    hits = [code for code, ring in RINGS if inside(ring, ra1875 / 15, dec1875)]
    assert len(hits) == 1, f'({ra}, {dec}) falls in {hits}'
    return hits[0]


def outline(ring):
    """A B1875 ring as J2000 [ra, dec] degrees, a vertex at least every degree, without the closing repeat."""
    points = []
    for (a, d), (b, e) in zip(ring, ring[1:]):
        step = arc(a, b)
        length = abs(step) * 15 * math.cos(math.radians(d)) if d == e else abs(e - d)
        n = max(1, math.ceil(length))
        for i in range(n):
            ra, dec = rotate(TO_J2000, ((a + step * i / n) % 24) * 15, d + (e - d) * i / n)
            points.append([round(ra, 4), round(dec, 4)])
    return points


def colours():
    """Greedy DSATUR colouring: no two constellations sharing a boundary edge get the same colour."""
    colour = {}
    while len(colour) < len(NAMES):
        saturation = lambda c: len({colour[n] for n in NEIGHBOURS[c] if n in colour})
        code = max(sorted(c for c in NAMES if c not in colour), key=lambda c: (saturation(c), len(NEIGHBOURS[c])))
        colour[code] = next(p for p in PALETTE if p not in {colour.get(n) for n in NEIGHBOURS[code]})
    return colour


def tag(path, ra_key, dec_key):
    """Rewrites a CSV with `con` as its last column, keeping every other byte of each line."""
    lines = path.read_text().split('\n')
    assert lines[-1] == '', f'{path} does not end in a newline'
    lines = lines[:-1]
    if lines[0].endswith(',con'):
        lines = [line[:line.rindex(',')] for line in lines]
    rows = list(csv.reader(lines))
    assert len(rows) == len(lines), f'{path} has a field spanning lines'
    ra, dec = rows[0].index(ra_key), rows[0].index(dec_key)
    seen = {}
    tagged = [lines[0] + ',con'] + [
        line + ',' + seen.setdefault((row[ra], row[dec]), constellation(float(row[ra]), float(row[dec])))
        for line, row in zip(lines[1:], rows[1:])]
    path.write_text('\n'.join(tagged) + '\n')


def main():
    for catalog in CATALOGS:
        tag(*catalog)
    colour = colours()
    entries = [{'code': code, 'name': NAMES[code], 'color': colour[code],
                'rings': [outline(ring) for c, ring in RINGS if c == code]} for code in sorted(NAMES)]
    OUTLINES.write_text('[\n' + ',\n'.join(json.dumps(e, ensure_ascii=False, separators=(',', ':'))
                                          for e in entries) + '\n]\n')


if __name__ == '__main__':
    main()
