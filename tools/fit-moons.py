"""Fits a precessing ellipse to each major moon's JPL Horizons positions and writes MoonFits.swift.

    python3 -I tools/fit-moons.py OrreryKit/Sources/OrreryKit/MoonFits.swift

The model is `MoonFit.positionKm` in MoonOrbit.swift; keep the two the same.
"""
import csv, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from horizons import vectors, MAJOR

EPOCH = 2460676.5                              # 2025-01-01, the middle of the fitted 2000-2050
HALF_WIDTHS = [30, 200, 1000, 4000, 9131]      # days; each fit starts from the narrower one's
# Periods, in days, of the known wobbles in mean longitude: lunar evection, variation and
# annual equation; the Galileans' Laplace libration; Saturn's Mimas-Tethys and Enceladus-Dione pairs.
WOBBLES = {301: [31.812, 14.765, 365.26], 501: [437.6], 502: [437.6], 503: [437.6],
           601: [25772.0], 603: [25772.0], 602: [4050.0], 604: [4050.0],
           # Hyperion's libration with Titan; Janus and Epimetheus swapping orbits; Helene's libration with Dione;
           # Atlas, Prometheus and Pandora's resonances; the Sun's pull on Himalia and Phoebe over half a year.
           607: [640.0, 610.0, 674.0, 6850.0, 21.28, 22.0, 32.0, 63.6], 610: [2922.0, 974.0, 584.4], 612: [768.0],
           615: [15479.0, 1919.0, 7823.0, 4656.0, 1689.0, 1287.0],
           616: [17000.0, 7800.0, 5374.0, 4129.0, 3342.0], 617: [17000.0, 7800.0, 5374.0, 4129.0, 3342.0], 506: [248.0, 282.0, 253.0, 2166.0], 609: [5378.0, 10759.0]}
# Oblateness (J2, radius in km) of the planets, for a first guess at how fast an inner moon's node turns.
OBLATE = {'Jupiter': (0.014696, 71492), 'Saturn': (0.016291, 60268), 'Neptune': (0.003411, 24764)}
INNER = {505, 514, 515, 516, 610, 611, 612, 615, 616, 617, 618, 803, 804, 805, 806, 807, 808}
# Eccentric or far-out moons, and Epimetheus with its swaps: short arcs mislead, so start from the table's period.
FROM_TABLE = {506, 802}
SWAPPING = {611}
ACCELERATING = {401}                           # Phobos is spiralling in
# Spin poles (right ascension, declination, J2000): the first guess at the axis each orbit precesses about.
POLES = {'Mars': (317.68, 52.89), 'Jupiter': (268.06, 64.50), 'Saturn': (40.589, 83.537),
         'Uranus': (77.311, 15.175), 'Neptune': (299.36, 43.46)}
# First guesses at how fast the node turns backwards, degrees a year; the fit refines them.
NODE_DEG_PER_YEAR = {301: 19.34, 401: 158.0, 402: 6.6, 601: 365.0, 602: 123.0, 603: 72.0, 604: 30.8,
                     605: 10.2, 705: 20.3, 801: 0.52}


def pole(parent):
    """The planet's spin pole in ecliptic axes; the ecliptic's own pole for the Moon."""
    if parent not in POLES:
        return (0.0, 0.0, 1.0)
    ra, dec = map(math.radians, POLES[parent])
    q = (math.cos(dec)*math.cos(ra), math.cos(dec)*math.sin(ra), math.sin(dec))
    o = math.radians(23.43928)
    return (q[0], math.cos(o)*q[1] + math.sin(o)*q[2], -math.sin(o)*q[1] + math.cos(o)*q[2])


def axes(z0, tilt_x, tilt_y):
    """The reference plane's axes, its pole tipped from z0 by the two fitted tilts."""
    x0 = unit(cross((0, 0, 1), z0)) if abs(z0[2]) < 0.999999 else (1.0, 0.0, 0.0)
    y0 = cross(z0, x0)
    z = unit(tuple(z0[d] + tilt_x*x0[d] + tilt_y*y0[d] for d in range(3)))
    x = unit(cross((0, 0, 1), z)) if abs(z[2]) < 0.999999 else unit(cross((0, 1, 0), z))
    return x, cross(z, x), z


def dot(a, b):
    return sum(u*v for u, v in zip(a, b))


def cross(a, b):
    return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])


def unit(a):
    length = math.sqrt(sum(v*v for v in a))
    return tuple(v/length for v in a)


def position(p, x, y, z, periods, t):
    a, L0, n, q, k0, h0, apsis, i, node0, node_rate = p[:10]
    wobble = sum(p[10+2*j]*math.sin(2*math.pi*t/P) + p[11+2*j]*math.cos(2*math.pi*t/P) for j, P in enumerate(periods))
    L = L0 + n*t + q*(t/1e4)**2 + wobble
    e = min(0.95, math.hypot(k0, h0))             # a trial step must not leave the ellipse
    peri = math.atan2(h0, k0) + apsis*t
    node = node0 + node_rate*t
    M = L - peri
    E = M
    for _ in range(8):
        E -= (E - e*math.sin(E) - M) / (1 - e*math.cos(E))
    X, Y = a*(math.cos(E) - e), a*math.sqrt(1 - e*e)*math.sin(E)
    # Argument of latitude: true anomaly plus periapsis measured from the node.
    u = math.atan2(Y, X) + peri - node
    r = math.hypot(X, Y)
    cn, sn, ci, si = math.cos(node), math.sin(node), math.cos(i), math.sin(i)
    return tuple(r*(math.cos(u)*(cn*x[d] + sn*y[d]) + math.sin(u)*(ci*(cn*y[d] - sn*x[d]) + si*z[d])) for d in range(3))


def solve(A, b):
    n = len(b)
    M = [row[:] + [b[i]] for i, row in enumerate(A)]
    for c in range(n):
        pivot = max(range(c, n), key=lambda r: abs(M[r][c]))
        M[c], M[pivot] = M[pivot], M[c]
        for r in range(c+1, n):
            f = M[r][c] / M[c][c]
            M[r] = [u - f*v for u, v in zip(M[r], M[c])]
    out = [0.0]*n
    for r in reversed(range(n)):
        out[r] = (M[r][n] - sum(M[r][c]*out[c] for c in range(r+1, n))) / M[r][r]
    return out


def fit(p, residuals, steps, iterations=40):
    """Levenberg-Marquardt with a numerical Jacobian."""
    damping, r = 1e-3, residuals(p)
    cost = sum(v*v for v in r)
    for _ in range(iterations):
        J = []
        for j, step in enumerate(steps):
            nudged = p[:]; nudged[j] += step
            J.append([(u - v)/step for u, v in zip(residuals(nudged), r)])
        JtJ = [[sum(u*v for u, v in zip(a, b)) for b in J] for a in J]
        g = [-sum(u*v for u, v in zip(a, r)) for a in J]
        while damping < 1e12:
            delta = solve([[v*(1 + damping) + 1e-30 if i == j else v for j, v in enumerate(row)]
                           for i, row in enumerate(JtJ)], g)
            trial = [u + v for u, v in zip(p, delta)]
            trial_r = residuals(trial)
            trial_cost = sum(v*v for v in trial_r)
            if trial_cost < cost:
                break
            damping *= 10
        else:
            break
        done = cost - trial_cost < 1e-9*cost
        p, r, cost, damping = trial, trial_r, trial_cost, damping/10
        if done:
            break
    return p, math.sqrt(cost/(len(r)/3))


def swapping(code, parent, x, y):
    """Epimetheus trades orbits with Janus every four years, swinging far in longitude: a near-triangle wave, too
    big for the fit to find from nothing. Finds its period and a first L0, n and odd harmonics by linear least squares."""
    samples = vectors(code, parent, start=EPOCH - 9131, stop=EPOCH + 9131, step=5.0)
    times, angles = [jd - EPOCH for jd, _ in samples], [math.atan2(dot(r, y), dot(r, x)) for _, r in samples]
    swept = [0.0]
    # Five days is over seven orbits, so unwrap against the rate measured over an hour.
    hour = vectors(code, parent, tlist=[EPOCH, EPOCH + 1/24])
    rate = math.acos(dot(unit(hour[0][1]), unit(hour[1][1])))*24
    for k in range(1, len(angles)):
        step = angles[k] - angles[k-1]
        expected = rate*(times[k] - times[k-1])
        swept.append(swept[-1] + step + 2*math.pi*round((expected - step)/(2*math.pi)))
    values = [angles[0] + v for v in swept]
    best = None
    for tenth in range(28000, 30500, 25):
        periods = [tenth/10/k for k in (1, 3, 5, 7)]
        rows_ = [[1.0, t/9131] + [g(2*math.pi*t/P) for P in periods for g in (math.sin, math.cos)] for t in times]
        cols = list(zip(*rows_))
        c = solve([[dot(u, v) for v in cols] for u in cols], [dot(u, values) for u in cols])
        cost = sum((dot(row, c) - v)**2 for row, v in zip(rows_, values))
        if best is None or cost < best[0]:
            best = cost, periods, c
    _, periods, c = best
    # Three smaller terms the wave leaves behind; the fit finds their amplitudes from nothing.
    return periods + [325.0, 265.0, 3649.0], c[0], c[1]/9131, c[2:] + [0.0]*6


def fit_moon(row):
    code, parent, period = int(row['code']), row['parent'], float(row['period_days'])
    periods = WOBBLES.get(code, [])
    # A first orbit plane and mean motion, from pairs of positions an eighth of an orbit apart.
    times = [EPOCH + (k - 20)*1.37 for k in range(40)]
    early = vectors(code, parent, tlist=[f'{t:.6f}' for t in times])
    late = vectors(code, parent, tlist=[f'{t + period/8:.6f}' for t in times])
    normals = [unit(cross(a[1], b[1])) for a, b in zip(early, late)]
    swept = [math.acos(dot(unit(a[1]), unit(b[1]))) for a, b in zip(early, late)]
    n = sum(swept)/len(swept)/(period/8)
    a = sum(math.hypot(*v[1]) for v in early)/len(early)
    z0 = pole(parent)
    x, y, z = axes(z0, 0.0, 0.0)
    t0, first, normal = early[20][0] - EPOCH, early[20][1], normals[20]
    i = math.acos(max(-1, min(1, dot(normal, z))))
    node = math.atan2(dot(normal, x), -dot(normal, y))
    N = tuple(math.cos(node)*x[d] + math.sin(node)*y[d] for d in range(3))
    L0 = math.atan2(dot(first, cross(normal, N)), dot(first, N)) + node - n*t0
    turn = NODE_DEG_PER_YEAR.get(code, 0.0)
    if code in INNER:
        j2, radius = OBLATE[parent]
        turn = 1.5*(360*365.25/period)*j2*(radius/float(row['a_km']))**2
    node_rate = -math.radians(turn)/365.25
    apsis = 2*math.pi/3232 if code == 301 else -node_rate
    # The Moon precesses about the ecliptic pole, so that one is not fitted.
    tilts = [] if parent == 'Earth' else [0.0, 0.0]
    size = 10 + 2*len(periods)
    halves, starts = HALF_WIDTHS, [(0.01, 0.0)]
    if code in FROM_TABLE:
        n = 2*math.pi/period
        L0 = math.atan2(dot(first, cross(normal, N)), dot(first, N)) + node - n*t0
        halves = HALF_WIDTHS[1:] if period > 100 else HALF_WIDTHS
        e0 = float(row['e'])
        starts = [(e0*math.cos(k*math.pi/4), e0*math.sin(k*math.pi/4)) for k in range(8)]
    p = [a, L0, n, 0.0, *starts[0], apsis, i, node - node_rate*t0, node_rate] + [0.0]*(2*len(periods)) + tilts
    if code in SWAPPING:
        periods, p[1], p[2], waves = swapping(code, parent, x, y)
        size = 10 + len(waves)
        p = p[:10] + waves + tilts
        halves, starts = HALF_WIDTHS[-1:], [(0.01, 0.0)]
    for half in halves:
        samples = vectors(code, parent, start=EPOCH - half, stop=EPOCH + half, step=2*half/397)

        def residuals(q):
            out = []
            frame = axes(z0, *q[size:]) if tilts else (x, y, z)
            for jd, ref in samples:
                ours = position(q, *frame, periods, jd - EPOCH)
                out.extend((u - v)/a for u, v in zip(ours, ref))
            # A faint pull to zero on the acceleration and wobbles, unconstrained on short spans.
            out.append(q[3] if code in ACCELERATING else 1e3*q[3])
            out.extend(0.05*v for v in q[10:size])
            out.extend([0.0]*(-len(out) % 3))
            return out

        steps = [a*1e-6, 1e-6, 1e-7/half, 1e-6, 1e-6, 1e-6, 1e-6/half, 1e-6, 1e-4, 1e-6/half] + [1e-6]*(2*len(periods) + len(tilts))
        # The first span picks the best of the starting periapsides.
        tries = [p[:4] + list(s) + p[6:] for s in starts] if half == halves[0] else [p]
        p, rms = min((fit(t, residuals, steps) for t in tries), key=lambda result: result[1])
    degrees = math.degrees(rms)
    print(f"{row['name']:10s} rms {degrees:.2f} deg", flush=True)
    return code, row['name'], p[:size], *(axes(z0, *p[size:]) if tilts else (x, y, z)), periods


def main(out_path):
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Orrery', 'moons.csv')
    with open(path) as source:
        rows = {int(r['code']): r for r in csv.DictReader(l for l in source if not l.startswith('#'))}
    fits = [fit_moon(rows[code]) for code in MAJOR]
    vec = lambda v: f"SIMD3({', '.join(repr(c) for c in v)})"
    with open(out_path, 'w') as out:
        out.write('// Fitted to NASA/JPL Horizons, 2000-2050. Built by tools/fit-moons.py. Do not edit by hand.\n\n'
                  'extension MoonFit {\n    static let byCode: [Int: MoonFit] = [\n')
        for code, name, p, x, y, z, periods in fits:
            a, L0, n, q, k0, h0, apsis, i, node0, node_rate = p[:10]
            wobbles = ', '.join(f'({P!r}, {p[10+2*j]!r}, {p[11+2*j]!r})' for j, P in enumerate(periods))
            out.write(f'        // {name}\n'
                      f'        {code}: MoonFit(a: {a!r}, l0: {L0!r}, n: {n!r}, q: {q!r}, e: {math.hypot(k0, h0)!r},\n'
                      f'                     peri0: {math.atan2(h0, k0)!r}, periRate: {apsis!r}, i: {i!r}, node0: {node0!r}, nodeRate: {node_rate!r},\n'
                      f'                     x: {vec(x)},\n                     y: {vec(y)},\n                     z: {vec(z)},\n'
                      f'                     wobbles: [{wobbles}]),\n')
        out.write('    ]\n}\n')


if __name__ == '__main__':
    main(sys.argv[1])
