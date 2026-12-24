"""Writes MoonAccuracyTests.swift: Horizons positions on dates tools/fit-moons.py does not fit to.

    python3 -I tools/moon-fixture.py
"""
import csv, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from horizons import vectors, MAJOR

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rows = {int(r['code']): r for r in csv.DictReader(l for l in open(f'{root}/Orrery/moons.csv') if not l.startswith('#'))}
# Dates the fit does not sample: 2003, 2011, 2019, 2026-12-23, 2034, 2047,
# and the worst found for the loosely fitted moons: 2000, 2010, 2025, 2042.
dates = [2451600.37, 2452700.3, 2455223.17, 2455700.7, 2458600.1, 2460959.27, 2461397.5, 2464100.9, 2467299.17, 2468800.2]
lines = []
for code in MAJOR:
    r = rows[code]
    for jd, p in vectors(code, r['parent'], tlist=dates):
        lines.append(f'    ({code}, {jd}, SIMD3({p[0]:.0f}, {p[1]:.0f}, {p[2]:.0f})),')
    print(r['name'])
with open(f'{root}/OrreryKit/Tests/OrreryKitTests/MoonAccuracyTests.swift', 'w') as out:
    out.write('''import Foundation
import Testing
@testable import OrreryKit

// Where the sized moons really are, to the km, from JPL Horizons (planet-centred, ecliptic J2000).
// These dates are not among the ones tools/fit-moons.py fits to. Built by tools/moon-fixture.py.
private let horizons: [(code: Int, jd: Double, km: SIMD3<Double>)] = [
''' + '\n'.join(lines) + '''
]

@Test func sizedMoonsAreWithinTwoDegreesOfJPL() {
    var worst: [Int: Double] = [:]
    for row in horizons {
        let moon = moons.first { $0.code == row.code }!
        let ours = moon.positionKm(at: row.jd)
        let cosine = (ours * row.km).sum() / ((ours * ours).sum() * (row.km * row.km).sum()).squareRoot()
        worst[row.code] = max(worst[row.code] ?? 0, acos(min(1, max(-1, cosine))) * 180 / .pi)
    }
    #expect(worst.count == 41)
    for (code, degrees) in worst.sorted(by: { $0.key < $1.key }) {
        // Looser for Nereid's very stretched orbit and for Epimetheus, Atlas, Prometheus and Pandora, which
        // pull each other about chaotically.
        #expect(degrees < ([611, 615, 616, 617, 802].contains(code) ? 4 : 2), "moon \\(code) is \\(degrees) degrees off")
    }
}
''')
