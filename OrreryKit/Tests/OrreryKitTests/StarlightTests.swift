import Foundation
import Testing
@testable import OrreryKit

// Star brightness and size from real data (#20). Every expected number below is worked by hand from the
// issue's formulas, not from the code: luminosity L = R^2 (Teff/5772)^4 in Suns, absolute magnitude
// M = 4.83 - 2.5 log10(L), apparent magnitude m = M + 5 log10(d/10) for d in parsecs, and a real disk of
// angular size 2R/d. The tuned (Realism off) curve is opacity clamp(1.04 - 0.04m, 0.12, 1) and diameter
// clamp(4.6 - 0.14m, 0.9, 7); Realism on keeps true flux ratios, opacity min(1, 10^(-0.4(m - 2.75))) and
// point diameter min(16, 2.5 * 10^(-0.2(m - 2.75))), with no floor under either.

/// The focal length in points of a phone screen 393 points on its shorter side: 393 * 0.95.
let focal = 373.35

func bareStar(distance: Double? = nil, teff: Double? = nil, radius: Double? = nil, vmag: Double? = nil) -> Star {
    Star(name: "Test", distance: distance, ra: 0, dec: 0, teff: teff, radius: radius, mass: nil,
         spectral: nil, vmag: vmag, planets: [])
}

@Test func absoluteMagnitudeFromVisualMagnitudeAndDistance() {
    // HD 3, the bright-star catalog's first row: V = 6.70 at 158.39 parsecs.
    // M = 6.70 - 5 log10(15.839) = 6.70 - 5.9986 = 0.70.
    #expect(close(bareStar(distance: 158.39, vmag: 6.7).absoluteMagnitude, 0.7014, 1e-3))
    // Sirius: V = -1.46 at 2.64 parsecs, M = -1.46 - 5 log10(0.264) = -1.46 + 2.892 = 1.43.
    #expect(close(bareStar(distance: 2.64, vmag: -1.46).absoluteMagnitude, 1.432, 1e-3))
}

@Test func absoluteMagnitudeFromRadiusAndTemperature() {
    #expect(close(Star.sun.absoluteMagnitude, 4.83, 1e-9)) // R = 1, Teff = 5772, so L = 1
    // Ten times the Sun's radius at the Sun's temperature: L = 100, M = 4.83 - 5 = -0.17.
    #expect(close(bareStar(teff: 5772, radius: 10).absoluteMagnitude, -0.17, 1e-9))
    // Twice the Sun's temperature at the Sun's radius: L = 16, M = 4.83 - 2.5 log10(16) = 1.82.
    #expect(close(bareStar(teff: 11544, radius: 1).absoluteMagnitude, 1.8197, 1e-3))
}

@Test func missingDataFallsBackToAMiddleBrightness() {
    // No magnitude, no distance, no size, no temperature: the estimate is M = 6, a middling star,
    // so at 10 parsecs m = M = 6 and the tuned curve gives opacity 1.04 - 0.24 = 0.80, diameter 4.6 - 0.84 = 3.76.
    let unknown = bareStar()
    #expect(unknown.absoluteMagnitude == 6)
    let dot = starDot(unknown, distance: 10, focal: focal, realism: false)
    #expect(close(dot.magnitude, 6, 1e-9) && close(dot.opacity, 0.80, 1e-9) && close(dot.diameter, 3.76, 1e-9))
    // Half-known stars fall back too: a magnitude with no distance, a temperature with no radius.
    #expect(bareStar(vmag: 2).absoluteMagnitude == 6)
    #expect(bareStar(teff: 5000).absoluteMagnitude == 6)
    #expect(bareStar(distance: 50).absoluteMagnitude == 6)
}

@Test func theSunAtTenParsecsAndAtOneAU() {
    // At 10 parsecs the apparent magnitude is the absolute magnitude, 4.83.
    let far = starDot(.sun, distance: 10, focal: focal, realism: false)
    #expect(close(far.magnitude, 4.83, 1e-9))
    #expect(close(far.opacity, 0.8468, 1e-3) && close(far.diameter, 3.9238, 1e-3)) // 1.04 - 0.04*4.83; 4.6 - 0.14*4.83
    let farReal = starDot(.sun, distance: 10, focal: focal, realism: true)
    // 10^(-0.4 * 2.08) = 0.147; 2.5 * 10^(-0.2 * 2.08) = 0.959.
    #expect(close(farReal.opacity, 0.1472, 1e-3) && close(farReal.diameter, 0.9593, 1e-3))
    // At 1 AU (1/206265 parsecs) m = 4.83 + 5 log10(1/2062650) = -26.74, the Sun's known apparent magnitude.
    let near = starDot(.sun, distance: 1.0 / 206265, focal: focal, realism: true)
    #expect(close(near.magnitude, -26.74, 0.01) && near.opacity == 1)
}

@Test func aGiantOutshinesARedDwarfAtTheSameDistance() {
    // Both 100 parsecs from the Sun, so M = V - 5: a giant of M = -4 and a red dwarf of M = 12.
    let giant = bareStar(distance: 100, teff: 4500, vmag: 1), dwarf = bareStar(distance: 100, teff: 3200, vmag: 17)
    for realism in [false, true] {
        let g = starDot(giant, distance: 100, focal: focal, realism: realism)
        let d = starDot(dwarf, distance: 100, focal: focal, realism: realism)
        #expect(g.opacity > d.opacity && g.diameter > d.diameter)
    }
    // Tuned, from 100 parsecs: the giant is m = 1 (opacity 1, diameter 4.46), the dwarf m = 17
    // (opacity 1.04 - 0.68 = 0.36, diameter 4.6 - 2.38 = 2.22).
    let g = starDot(giant, distance: 100, focal: focal, realism: false)
    let d = starDot(dwarf, distance: 100, focal: focal, realism: false)
    #expect(close(g.opacity, 1, 1e-9) && close(g.diameter, 4.46, 1e-9))
    #expect(close(d.opacity, 0.36, 1e-9) && close(d.diameter, 2.22, 1e-9))
}

@Test func flyingTowardAStarBrightensItAndAwayFadesIt() {
    for realism in [false, true] {
        let dots = [1000.0, 100, 10, 1].map { starDot(.sun, distance: $0, focal: focal, realism: realism) }
        for (farther, nearer) in zip(dots, dots.dropFirst()) {
            #expect(nearer.opacity >= farther.opacity && nearer.diameter >= farther.diameter)
            #expect(nearer.magnitude < farther.magnitude)
        }
        #expect(dots.last!.opacity > dots.first!.opacity && dots.last!.diameter > dots.first!.diameter)
    }
    // Tuned, the Sun at 1000, 100, 10 parsecs is m = 14.83, 9.83, 4.83: opacities 0.4468, 0.6468, 0.8468.
    let opacities = [1000.0, 100, 10].map { starDot(.sun, distance: $0, focal: focal, realism: false).opacity }
    #expect(close(opacities[0], 0.4468, 1e-3) && close(opacities[1], 0.6468, 1e-3) && close(opacities[2], 0.8468, 1e-3))
}

@Test func realismIsFarDimmerForAFaintStarAndHasNoFloor() {
    // A red dwarf of M = 12 seen from 100 parsecs is m = 17. Tuned it still shows (opacity 0.36 above);
    // real, its opacity is 10^(-0.4 * 14.25) = 10^-5.7, about 2e-6: effectively gone, as it should be.
    let dwarf = bareStar(distance: 100, teff: 3200, vmag: 17)
    let real = starDot(dwarf, distance: 100, focal: focal, realism: true)
    #expect(close(real.opacity, 2e-6, 1e-6) && real.diameter < 0.01)
    #expect(real.opacity < starDot(dwarf, distance: 100, focal: focal, realism: false).opacity / 1000)
}

@Test func tunedNeverVanishes() {
    // The faintest case: M = 18 at 10,000 parsecs is m = 33, past both ends of the tuned curve,
    // so it sits on the floor instead of disappearing.
    let dot = starDot(bareStar(distance: 100, vmag: 23), distance: 10000, focal: focal, realism: false)
    #expect(close(dot.magnitude, 33, 1e-9) && dot.opacity == 0.12 && dot.diameter == 0.9)
}

@Test func aCloseStarShowsItsRealDisk() {
    // The Sun's disk from 0.1 AU: angular size 2R/d with R = 2.2546e-8 parsecs, d = 0.1/206265 parsecs,
    // is 0.0930 radians, 34.7 points at this focal length. That beats the point size in both modes.
    let au = 1.0 / 206265
    for realism in [false, true] {
        #expect(close(starDot(.sun, distance: au / 10, focal: focal, realism: realism).diameter, 34.72, 0.05))
    }
    // From 1 AU the disk is 3.47 points, smaller than the brightness point, so brightness sets the size.
    #expect(starDot(.sun, distance: au, focal: focal, realism: false).diameter == 7) // tuned cap
    #expect(starDot(.sun, distance: au, focal: focal, realism: true).diameter == 16) // realism point cap
    // A giant with no measured radius: M = -4 at a K giant's 4500 K means L = 10^(8.83/2.5) = 3404 Suns,
    // so R = sqrt(3404) / (4500/5772)^2 = 96 Suns, estimated. From 1 AU its disk is 96 * 3.47 = 333 points.
    let giant = bareStar(distance: 100, teff: 4500, vmag: 1)
    #expect(close(giant.diskRadius, 96.0, 0.5))
    #expect(close(starDot(giant, distance: au, focal: focal, realism: true).diameter, 333, 3))
    // A measured radius is used as measured.
    #expect(bareStar(teff: 5772, radius: 10).diskRadius == 10)
}

@Test func theBrightStarLoaderReadsTheVisualMagnitudeColumn() {
    // The trailing vmag column; a row without one (the old five-column file) still loads, with no magnitude.
    let csv = """
        name,ra,dec,distance,spectral,vmag
        HD 3,1.29066,45.22903,158.39,A0Vn_lB,6.7
        Old Row,10,20,50,G5III
        No Distance,30,-10,,K0III,5.25
        """
    let stars = Catalog.otherStars(near: [], csv: csv)
    #expect(stars.count == 3)
    #expect(stars[0].vmag == 6.7 && close(stars[0].absoluteMagnitude, 0.7014, 1e-3))
    #expect(stars[1].vmag == nil && stars[1].absoluteMagnitude == 6) // fallback estimate
    #expect(stars[2].vmag == 5.25 && stars[2].distance == nil && stars[2].absoluteMagnitude == 6)
}
