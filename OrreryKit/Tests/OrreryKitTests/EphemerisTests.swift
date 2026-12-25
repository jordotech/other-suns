import Foundation
import Testing
@testable import OrreryKit

// JPL Horizons (DE441) positions in km, ecliptic J2000: planets from the Sun, the Moon from Earth, in 1975 BC, 2 BC,
// AD 999, 2000, 2026 and 2680. Jupiter outward are the centres of mass of the planet and its moons.
private let horizons: [(name: String, jd: Double, km: SIMD3<Double>)] = [
    ("Mercury", 1000000.5, SIMD3(43790424, 20792518, -2871198)),
    ("Mercury", 1721058.5, SIMD3(13276920, -66211929, -6515654)),
    ("Mercury", 2086303.25, SIMD3(1817872, -68865459, -5705376)),
    ("Mercury", 2451600.37, SIMD3(-36972415, 33594585, 6137878)),
    ("Mercury", 2461397.5, SIMD3(-19623919, -66863246, -3664521)),
    ("Mercury", 2700000.5, SIMD3(53913755, -6147347, -5361088)),
    ("Venus", 1000000.5, SIMD3(-83572060, -68549615, 4751116)),
    ("Venus", 1721058.5, SIMD3(-95080955, -50990191, 5182249)),
    ("Venus", 2086303.25, SIMD3(104011142, 30468918, -5743525)),
    ("Venus", 2451600.37, SIMD3(2224010, -108726448, -1614390)),
    ("Venus", 2461397.5, SIMD3(-64399097, 85914165, 4896517)),
    ("Venus", 2700000.5, SIMD3(19600998, 105974518, 526848)),
    ("Earth", 1000000.5, SIMD3(13396741, 146280246, 1342545)),
    ("Earth", 1721058.5, SIMD3(-89346692, 117155545, 538503)),
    ("Earth", 2086303.25, SIMD3(-63089154, 132906032, 297211)),
    ("Earth", 2451600.37, SIMD3(-135872019, 58895837, -349)),
    ("Earth", 2461397.5, SIMD3(-1997057, 147139273, -9554)),
    ("Earth", 2700000.5, SIMD3(-148889894, -5980963, 36487)),
    ("Mars", 1000000.5, SIMD3(193784843, 102564926, -4397464)),
    ("Mars", 1721058.5, SIMD3(-159525024, -165786435, 1274329)),
    ("Mars", 2086303.25, SIMD3(-131120400, 207754107, 7765235)),
    ("Mars", 2451600.37, SIMD3(180107454, 117450785, -1966970)),
    ("Mars", 2461397.5, SIMD3(-138808658, 202308885, 7643166)),
    ("Mars", 2700000.5, SIMD3(-168636513, -164004328, 426069)),
    ("Jupiter", 1000000.5, SIMD3(674516521, 321929249, -17448638)),
    ("Jupiter", 1721058.5, SIMD3(-812604058, 18200661, 19019543)),
    ("Jupiter", 2086303.25, SIMD3(146265508, -763681769, -654074)),
    ("Jupiter", 2451600.37, SIMD3(558559324, 491283272, -14545298)),
    ("Jupiter", 2461397.5, SIMD3(-590184785, 536720154, 10975089)),
    ("Jupiter", 2700000.5, SIMD3(-772132238, 245341141, 15927908)),
    ("Saturn", 1000000.5, SIMD3(170684116, 1320787621, -35205373)),
    ("Saturn", 1721058.5, SIMD3(40036061, 1340525440, -28730696)),
    ("Saturn", 2086303.25, SIMD3(539297333, 1235814666, -44240984)),
    ("Saturn", 2451600.37, SIMD3(922271763, 1014493648, -54327833)),
    ("Saturn", 2461397.5, SIMD3(1366647627, 331809216, -60179725)),
    ("Saturn", 2700000.5, SIMD3(215981311, 1338769467, -30632926)),
    ("Uranus", 1000000.5, SIMD3(-2407981937, -1350401832, 27408879)),
    ("Uranus", 1721058.5, SIMD3(2748296678, 1156972935, -32132185)),
    ("Uranus", 2086303.25, SIMD3(2945921456, -565748646, -41182349)),
    ("Uranus", 2451600.37, SIMD3(2181032161, -2032370921, -35828579)),
    ("Uranus", 2461397.5, SIMD3(1292026200, 2603101658, -7084708)),
    ("Uranus", 2700000.5, SIMD3(2951624360, -574533754, -39868075)),
    ("Neptune", 1000000.5, SIMD3(-687752156, -4474701278, 107855086)),
    ("Neptune", 1721058.5, SIMD3(-1257864446, -4354089186, 118503404)),
    ("Neptune", 2086303.25, SIMD3(716078154, -4464531502, 75449766)),
    ("Neptune", 2451600.37, SIMD3(2536367328, -3723935718, 18237572)),
    ("Neptune", 2461397.5, SIMD3(4461342072, 245591339, -107868586)),
    ("Neptune", 2700000.5, SIMD3(4402019028, -796764393, -85152790)),
    ("Moon", 1000000.5, SIMD3(-279625, -293506, -24159)),
    ("Moon", 1721058.5, SIMD3(359277, 124788, 32278)),
    ("Moon", 2086303.25, SIMD3(-310128, 194617, 31194)),
    ("Moon", 2451600.37, SIMD3(-243189, -314344, 34278)),
    ("Moon", 2461397.5, SIMD3(88685, 346129, 29125)),
    ("Moon", 2700000.5, SIMD3(-212304, 324992, -14218)),
]

/// Total solar eclipses from NASA's Five Millennium Canon: the dynamical date of the middle, and how far the middle of
/// the shadow passes from Earth's centre, in Earth radii.
private let eclipses: [(jd: Double, miss: Double)] = [
    (1507900.31169, 0.3201), // 585 BC, the one Thales is said to have foretold
    (2457987.26852, 0.4367), // 2017 August 21
    (2460409.26284, 0.3431), // 2024 April 8
    (2461265.24104, 0.8977), // 2026 August 12
    (2461619.92211, 0.1421), // 2027 August 2
    (2800099.80809, 0.5696), // 2954 April 24
]

private let solar = Galaxy(Catalog(stars: [.sun, host]), moons: moons)
private let moon = SavedLocation.Object.moon(name: "Moon", code: 301, planet: "Earth", star: "Sun")

@Test func planetsAndTheMoonAreWhereJPLHasThemOverFourThousandYears() throws {
    // Degrees: a little over what JPL gives for the planets' formula.
    let limits = ["Mercury": 0.03, "Venus": 0.03, "Earth": 0.03, "Mars": 0.06, "Jupiter": 0.25, "Saturn": 0.4,
                  "Uranus": 0.7, "Neptune": 0.2]
    let sun = OrbitAxes(of: .sun)
    for row in horizons {
        let ours: SIMD3<Double>
        if row.name == "Moon" {
            ours = try #require(solar.offsetKm(of: moon, at: row.jd)) - #require(solar.offsetKm(of: .planet("Earth", star: "Sun"), at: row.jd))
        } else {
            ours = try #require(solar.offsetKm(of: .planet(row.name, star: "Sun"), at: row.jd))
        }
        // The Moon's series is 10 arcseconds off in our time, and drifts as the tides slow it, 4,000 years back.
        let limit = limits[row.name] ?? (abs(row.jd - 2456000) < 20000 ? 0.005 : 0.06)
        let off = length(ours - sun.galaxy(row.km)) / length(row.km) * 180 / .pi
        #expect(off < limit, "\(row.name) at \(row.jd) is \(off) degrees off")
    }
}

@Test func theMoonsShadowMeetsEarthWhenNASASaysItDoes() throws {
    for eclipse in eclipses {
        // How far the line from the Sun through the Moon passes from Earth's centre, each 10 seconds for an hour.
        let passes = try stride(from: -180.0, through: 180, by: 1).map { step in
            let jd = eclipse.jd + step / 8640
            let earth = try #require(solar.offsetKm(of: .planet("Earth", star: "Sun"), at: jd))
            let at = try #require(solar.offsetKm(of: moon, at: jd)), way = at / length(at)
            #expect(length(at) < length(earth)) // between the Sun and Earth
            return (minutes: step / 6, miss: length(earth - way * (earth * way).sum()) / 6378.137)
        }
        let middle = passes.min { $0.miss < $1.miss }!
        #expect(abs(middle.minutes) < 5, "\(eclipse.jd) is \(middle.minutes) minutes off")
        #expect(abs(middle.miss - eclipse.miss) < 0.03, "\(eclipse.jd) misses by \(middle.miss)")
    }
}

@Test func theClockIsBehindDynamicalTimeAsNASAHasIt() {
    // 585 BC, 1000, 1800, 2024, 2954: seconds from the same tables.
    for (jd, seconds, slack) in [(1507900.0, 18384.0, 200.0), (2086308, 1570, 600), (2378497, 14, 1), (2460311, 69, 1), (2800125, 4084, 100)] {
        #expect(abs((dynamicalDate(jd) - jd) * 86400 - seconds) < slack)
    }
    // No jump where the tables meet the parabola.
    for jd in [2305447.5, 2460311.0] { #expect(abs((dynamicalDate(jd + 20) - dynamicalDate(jd - 20) - 40) * 86400) < 20) }
}

@Test func positionsStayRealNumbersFarOutsideTheirDates() {
    for jd in [-1e8, 0, 1e8] {
        for planet in Star.sun.planets { #expect(length(solar.offsetKm(of: .planet(planet.id, star: "Sun"), at: jd)!).isFinite) }
        #expect((3e5...4.5e5).contains(length(LunarSeries.positionKm(at: jd))))
    }
}

@Test func theSunsPlanetsKeepToTheZodiacInTheGalaxy() throws {
    // The ecliptic's pole is in Draco, at right ascension 18 h, declination 66.56 degrees; Earth stays square to it.
    let ra = 270 * Double.pi / 180, dec = 66.56 * Double.pi / 180
    let pole = SIMD3(cos(dec) * cos(ra), sin(dec), cos(dec) * sin(ra))
    for day in stride(from: 0.0, to: 365, by: 30) {
        let earth = try #require(solar.offsetKm(of: .planet("Earth", star: "Sun"), at: 2461041.5 + day))
        #expect(abs((earth * pole).sum() / length(earth)) < 1e-3)
    }
}
