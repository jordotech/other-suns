import Foundation

// Where the Solar System's bodies are at any date, to true scale. Our Moon is in LunarSeries.swift, the other moons in
// MoonOrbit.swift.

/// A planet's orbit and how it drifts, from JPL's "Approximate Positions of the Planets", tables 2a and 2b (Standish and
/// Williams, 1992): good from 3000 BC to AD 3000, to a minute or so of arc for the inner planets and within a degree for
/// the outer ones. AU and degrees at J2000, ecliptic J2000 axes, and the change a century.
struct SolarElements: Sendable, Equatable {
    let axis, e, tilt, longitude, perihelion, node: Double
    let axisRate, eRate, tiltRate, longitudeRate, perihelionRate, nodeRate: Double
    /// Jupiter to Neptune pull each other to and fro along their orbits.
    var b = 0.0, c = 0.0, s = 0.0, f = 0.0

    /// Centuries past J2000, held at the ends of the dates the slow drifts are good for. Past them a planet still goes
    /// round, on the orbit it had there.
    static func held(_ t: Double) -> Double { max(-50, min(10, t)) }

    /// Days to go round once.
    var period: Double { 360 / longitudeRate * 36525 }

    /// Degrees past perihelion, were it to go round evenly, `t` centuries past J2000.
    func anomaly(_ t: Double) -> Double {
        let h = Self.held(t), pull = f * h * .pi / 180
        return (longitude + longitudeRate * t).truncatingRemainder(dividingBy: 360) - perihelion - perihelionRate * h
            + b * h * h + c * cos(pull) + s * sin(pull)
    }

    static let planets: [String: SolarElements] = [
        "Mercury": .init(axis: 0.38709843, e: 0.20563661, tilt: 7.00559432, longitude: 252.25166724, perihelion: 77.45771895, node: 48.33961819,
                         axisRate: 0, eRate: 0.00002123, tiltRate: -0.00590158, longitudeRate: 149472.67486623, perihelionRate: 0.15940013, nodeRate: -0.12214182),
        "Venus": .init(axis: 0.72332102, e: 0.00676399, tilt: 3.39777545, longitude: 181.97970850, perihelion: 131.76755713, node: 76.67261496,
                       axisRate: -0.00000026, eRate: -0.00005107, tiltRate: 0.00043494, longitudeRate: 58517.81560260, perihelionRate: 0.05679648, nodeRate: -0.27274174),
        // The balance point of Earth and the Moon, up to 4,700 km from Earth's centre; `offsetKm` allows for it.
        "Earth": .init(axis: 1.00000018, e: 0.01673163, tilt: -0.00054346, longitude: 100.46691572, perihelion: 102.93005885, node: -5.11260389,
                       axisRate: -0.00000003, eRate: -0.00003661, tiltRate: -0.01337178, longitudeRate: 35999.37306329, perihelionRate: 0.31795260, nodeRate: -0.24123856),
        "Mars": .init(axis: 1.52371243, e: 0.09336511, tilt: 1.85181869, longitude: -4.56813164, perihelion: -23.91744784, node: 49.71320984,
                      axisRate: 0.00000097, eRate: 0.00009149, tiltRate: -0.00724757, longitudeRate: 19140.29934243, perihelionRate: 0.45223625, nodeRate: -0.26852431),
        "Jupiter": .init(axis: 5.20248019, e: 0.04853590, tilt: 1.29861416, longitude: 34.33479152, perihelion: 14.27495244, node: 100.29282654,
                         axisRate: -0.00002864, eRate: 0.00018026, tiltRate: -0.00322699, longitudeRate: 3034.90371757, perihelionRate: 0.18199196, nodeRate: 0.13024619,
                         b: -0.00012452, c: 0.06064060, s: -0.35635438, f: 38.35125),
        "Saturn": .init(axis: 9.54149883, e: 0.05550825, tilt: 2.49424102, longitude: 50.07571329, perihelion: 92.86136063, node: 113.63998702,
                        axisRate: -0.00003065, eRate: -0.00032044, tiltRate: 0.00451969, longitudeRate: 1222.11494724, perihelionRate: 0.54179478, nodeRate: -0.25015002,
                        b: 0.00025899, c: -0.13434469, s: 0.87320147, f: 38.35125),
        "Uranus": .init(axis: 19.18797948, e: 0.04685740, tilt: 0.77298127, longitude: 314.20276625, perihelion: 172.43404441, node: 73.96250215,
                        axisRate: -0.00020455, eRate: -0.00001550, tiltRate: -0.00180155, longitudeRate: 428.49512595, perihelionRate: 0.09266985, nodeRate: 0.05739699,
                        b: 0.00058331, c: -0.97731848, s: 0.17689245, f: 7.67025),
        "Neptune": .init(axis: 30.06952752, e: 0.00895439, tilt: 1.77005520, longitude: 304.22289287, perihelion: 46.68158724, node: 131.78635853,
                         axisRate: 0.00006447, eRate: 0.00000818, tiltRate: 0.00022400, longitudeRate: 218.46515314, perihelionRate: 0.01009938, nodeRate: -0.00606302,
                         b: -0.00041348, c: 0.68346318, s: -0.10162547, f: 7.67025),
    ]
}

/// The steady time the orbits run on, for a Julian date by the clock on the wall. Earth's turning drifts against it: 69
/// seconds in 2024, and hours in antiquity, which would put an eclipse on the wrong side of the world.
public func dynamicalDate(_ jd: Double) -> Double {
    let year = 2000 + (jd - 2451545) / 365.25
    // NASA's eclipse tables: seconds at the start of each half century, and a parabola outside them.
    let seconds = [120, 85, 49, 21, 9, 12, 14, 7, -3, 29, 64, 69] as [Double]
    let years = [1600, 1625, 1650, 1675, 1700, 1750, 1800, 1850, 1900, 1950, 2000, 2024] as [Double]
    let i = years.lastIndex { $0 <= year } ?? -1
    let ahead: Double
    if i < 0 || i == years.count - 1 {
        let u = (year - 1820) / 100, curve = -20 + 32 * u * u
        // The measured value is under the curve in 2024; the gap closes over the next century.
        ahead = i < 0 ? curve : curve - (-20 + 32 * 2.04 * 2.04 - 69) * max(0, 1 - (year - 2024) / 100)
    } else {
        ahead = seconds[i] + (seconds[i + 1] - seconds[i]) * (year - years[i]) / (years[i + 1] - years[i])
    }
    return jd + ahead / 86400
}

/// Which way a star's orbits lie: the galaxy directions of the axes its orbits are measured along, z square to them.
struct OrbitAxes {
    let x, y, z: SIMD3<Double>

    /// Kilometres in an AU.
    static let kmPerAU = 149_597_870.7

    /// Our own system lies in the ecliptic, tilted from the galaxy's level plane, which is Earth's equator; x points to
    /// the equinox. How other systems lie is mostly unknown, so they are drawn level.
    init(of star: Star) {
        let e = star.name == "Sun" ? 23.43928 * Double.pi / 180 : 0
        x = [1, 0, 0]; y = [0, sin(e), cos(e)]; z = [0, cos(e), -sin(e)]
    }

    func galaxy(_ p: SIMD3<Double>) -> SIMD3<Double> { x * p.x + y * p.y + z * p.z }

    /// How the orbits look to an eye that has the star straight ahead with this heading.
    func seen(from heading: Heading) -> SystemAngles {
        let (right, up, forward) = heading.axes
        let show = { (axis: SIMD3<Double>) in SIMD3((axis * right).sum(), (axis * up).sum(), -(axis * forward).sum()) }
        return SystemAngles(columns: show(x), show(y), show(z))
    }
}

extension Galaxy {
    /// Where an object is at a dynamical Julian date: km from its star, along the galaxy's axes. From the star and not
    /// the Sun, because a galaxy position is only good to metres at the nearest stars, and kilometres far off. nil when
    /// the catalog has lost the object, or its orbit is unknown.
    public func offsetKm(of object: SavedLocation.Object, at jd: Double) -> SIMD3<Double>? {
        switch object {
        case .star(let id):
            return star(id).map { _ in .zero }
        case .planet(let planet, let id):
            guard let star = star(id), let orbit = star.orbits.first(where: { $0.planet.id == planet })?.orbit else { return nil }
            var km = orbit.position(at: jd) * OrbitAxes.kmPerAU
            // The Moon is 1/81.3 of Earth, so the point the two circle is that much toward it.
            if id == "Sun", planet == "Earth" { km -= LunarSeries.positionKm(at: jd) / 82.3006 }
            return OrbitAxes(of: star).galaxy(km)
        case .moon(_, let code, let planet, let id):
            guard let star = star(id), let parent = offsetKm(of: .planet(planet, star: id), at: jd),
                  let moon = systemMoons(moons, star: id, parent: planet).first(where: { $0.code == code }) else { return nil }
            return parent + OrbitAxes(of: star).galaxy(moon.positionKm(at: jd))
        case .position:
            return nil
        }
    }
}

extension Galaxy {
    /// Which way the Sun is from one of its planets: a unit vector in ecliptic axes, as the system view has them.
    public func sunward(from planet: Planet.ID, at jd: Double) -> SIMD3<Double>? {
        guard let orbit = star("Sun")?.orbits.first(where: { $0.0.id == planet })?.1 else { return nil }
        let out = orbit.drifted(to: jd).position(at: jd), length = (out * out).sum().squareRoot()
        return length > 0 ? -out / length : nil
    }

    /// The angles that show one of the Sun's planets north up and mostly lit, from a little above its orbit, with
    /// the Sun off to the left so that some night shows.
    public func daySide(of planet: Planet.ID, at jd: Double) -> SystemAngles? {
        sunward(from: planet, at: jd).map { SystemAngles(tilt: .pi / 2 - 0.3, spin: -2 * .pi / 3 - atan2($0.y, $0.x)) }
    }
}
