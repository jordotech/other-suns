import Foundation

// Our Moon to about 10 arcseconds: the main terms of the ELP2000-82 lunar theory (Chapront-Touzé and Chapront, 1983), as
// shortened by Jean Meeus in Astronomical Algorithms, 2nd edition, chapter 47. The coefficients are from Astropy 1.3,
// coordinates/orbital_elements.py, which is under this license:
//
// Copyright (c) 2011-2016, Astropy Developers. All rights reserved.
//
// Redistribution and use in source and binary forms, with or without modification, are permitted provided that the
// following conditions are met:
// * Redistributions of source code must retain the above copyright notice, this list of conditions and the following
//   disclaimer.
// * Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following
//   disclaimer in the documentation and/or other materials provided with the distribution.
// * Neither the name of the Astropy Team nor the names of its contributors may be used to endorse or promote products
//   derived from this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES,
// INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
// DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
// SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
// SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY,
// WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

enum LunarSeries {
    /// Earth to the Moon in km, ecliptic J2000 axes, at a dynamical Julian date.
    static func positionKm(at jd: Double) -> SIMD3<Double> {
        let t = (jd - 2451545) / 36525, rad = Double.pi / 180
        func angle(_ c: [Double]) -> Double { c.reversed().reduce(0) { $0 * t + $1 }.truncatingRemainder(dividingBy: 360) * rad }
        // Mean longitude from the equinox of date, elongation, the Sun's and Moon's anomalies, distance from the node.
        let l = angle([218.3164477, 481267.88123421, -1.5786e-3, 1.85583502e-6, -1.53388349e-8])
        let d = angle([297.8501921, 445267.1114034, -1.8819e-3, 1.83194472e-6, -8.84447e-9])
        let m = angle([357.5291092, 35999.0502909, -1.536e-4, 4.08329931e-8])
        let mm = angle([134.9633964, 477198.8675055, 8.74140e-3, 1.43474081e-5, -6.79717238e-8])
        let f = angle([93.2720950, 483202.0175233, -3.65390e-3, -2.83607487e-7, 1.15833246e-9])
        let a1 = angle([119.75, 131.849]), a2 = angle([53.09, 479264.290]), a3 = angle([313.45, 481266.484])
        // Earth's orbit's stretch, which scales the terms with the Sun's anomaly. Held where its formula ends.
        let s = SolarElements.held(t), e = 1 - 0.002516 * s - 0.0000074 * s * s, powers = [1, e, e * e]
        var longitude = 3958 * sin(a1) + 1962 * sin(l - f) + 318 * sin(a2), distance = 0.0
        for c in lengthwise {
            let turn = c.d * d + c.m * m + c.mm * mm + c.f * f, k = powers[Int(abs(c.m))]
            longitude += c.sine * k * sin(turn)
            distance += c.cosine * k * cos(turn)
        }
        var latitude = -2235 * sin(l) + 382 * sin(a3) + 175 * sin(a1 - f) + 175 * sin(a1 + f) + 127 * sin(l - mm) - 115 * sin(l + mm)
        for c in crosswise {
            latitude += c.sine * powers[Int(abs(c.m))] * sin(c.d * d + c.m * m + c.mm * mm + c.f * f)
        }
        return fromDate(longitude: l + longitude * 1e-6 * rad, latitude: latitude * 1e-6 * rad, t: t) * (385000.56 + distance / 1000)
    }

    /// A direction measured from the ecliptic and equinox of a date, in J2000's: Meeus, chapter 21. The two planes cross
    /// at the node, `lean` apart, and the equinox has moved `drift` along.
    private static func fromDate(longitude: Double, latitude: Double, t: Double) -> SIMD3<Double> {
        let arcsecond = Double.pi / 648000, s = SolarElements.held(t)
        let lean = (47.0029 * s - 0.03302 * s * s + 0.00006 * s * s * s) * arcsecond
        let node = 174.876384 * .pi / 180 + (-869.8089 * s + 0.03536 * s * s) * arcsecond
        let drift = (5029.0966 * t + 1.11113 * t * t - 0.000006 * t * t * t) * arcsecond
        let along = longitude - node - drift
        let x = cos(latitude) * cos(along), across = cos(latitude) * sin(along), z = sin(latitude)
        let y = across * cos(lean) - z * sin(lean)
        return SIMD3(x * cos(node) - y * sin(node), x * sin(node) + y * cos(node), across * sin(lean) + z * cos(lean))
    }

    /// Multiples of the elongation, the Sun's anomaly, the Moon's and the distance from the node, then the size of the
    /// sine in longitude, in millionths of a degree, and of the cosine in distance, in metres.
    private static let lengthwise: [(d: Double, m: Double, mm: Double, f: Double, sine: Double, cosine: Double)] = [
        (0, 0, 1, 0, 6288774, -20905355), (2, 0, -1, 0, 1274027, -3699111), (2, 0, 0, 0, 658314, -2955968),
        (0, 0, 2, 0, 213618, -569925), (0, 1, 0, 0, -185116, 48888), (0, 0, 0, 2, -114332, -3149),
        (2, 0, -2, 0, 58793, 246158), (2, -1, -1, 0, 57066, -152138), (2, 0, 1, 0, 53322, -170733),
        (2, -1, 0, 0, 45758, -204586), (0, 1, -1, 0, -40923, -129620), (1, 0, 0, 0, -34720, 108743),
        (0, 1, 1, 0, -30383, 104755), (2, 0, 0, -2, 15327, 10321), (0, 0, 1, 2, -12528, 0),
        (0, 0, 1, -2, 10980, 79661), (4, 0, -1, 0, 10675, -34782), (0, 0, 3, 0, 10034, -23210),
        (4, 0, -2, 0, 8548, -21636), (2, 1, -1, 0, -7888, 24208), (2, 1, 0, 0, -6766, 30824),
        (1, 0, -1, 0, -5163, -8379), (1, 1, 0, 0, 4987, -16675), (2, -1, 1, 0, 4036, -12831),
        (2, 0, 2, 0, 3994, -10445), (4, 0, 0, 0, 3861, -11650), (2, 0, -3, 0, 3665, 14403),
        (0, 1, -2, 0, -2689, -7003), (2, 0, -1, 2, -2602, 0), (2, -1, -2, 0, 2390, 10056),
        (1, 0, 1, 0, -2348, 6322), (2, -2, 0, 0, 2236, -9884), (0, 1, 2, 0, -2120, 5751),
        (0, 2, 0, 0, -2069, 0), (2, -2, -1, 0, 2048, -4950), (2, 0, 1, -2, -1773, 4130),
        (2, 0, 0, 2, -1595, 0), (4, -1, -1, 0, 1215, -3958), (0, 0, 2, 2, -1110, 0),
        (3, 0, -1, 0, -892, 3258), (2, 1, 1, 0, -810, 2616), (4, -1, -2, 0, 759, -1897),
        (0, 2, -1, 0, -713, -2117), (2, 2, -1, 0, -700, 2354), (2, 1, -2, 0, 691, 0),
        (2, -1, 0, -2, 596, 0), (4, 0, 1, 0, 549, -1423), (0, 0, 4, 0, 537, -1117),
        (4, -1, 0, 0, 520, -1571), (1, 0, -2, 0, -487, -1739), (2, 1, 0, -2, -399, 0),
        (0, 0, 2, -2, -381, -4421), (1, 1, 1, 0, 351, 0), (3, 0, -2, 0, -340, 0),
        (4, 0, -3, 0, 330, 0), (2, -1, 2, 0, 327, 0), (0, 2, 1, 0, -323, 1165),
        (1, 1, -1, 0, 299, 0), (2, 0, 3, 0, 294, 0), (2, 0, -1, -2, 0, 8752),
    ]

    /// The same multiples, and the size of the sine in latitude, in millionths of a degree.
    private static let crosswise: [(d: Double, m: Double, mm: Double, f: Double, sine: Double)] = [
        (0, 0, 0, 1, 5128122), (0, 0, 1, 1, 280602), (0, 0, 1, -1, 277693),
        (2, 0, 0, -1, 173237), (2, 0, -1, 1, 55413), (2, 0, -1, -1, 46271),
        (2, 0, 0, 1, 32573), (0, 0, 2, 1, 17198), (2, 0, 1, -1, 9266),
        (0, 0, 2, -1, 8822), (2, -1, 0, -1, 8216), (2, 0, -2, -1, 4324),
        (2, 0, 1, 1, 4200), (2, 1, 0, -1, -3359), (2, -1, -1, 1, 2463),
        (2, -1, 0, 1, 2211), (2, -1, -1, -1, 2065), (0, 1, -1, -1, -1870),
        (4, 0, -1, -1, 1828), (0, 1, 0, 1, -1794), (0, 0, 0, 3, -1749),
        (0, 1, -1, 1, -1565), (1, 0, 0, 1, -1491), (0, 1, 1, 1, -1475),
        (0, 1, 1, -1, -1410), (0, 1, 0, -1, -1344), (1, 0, 0, -1, -1335),
        (0, 0, 3, 1, 1107), (4, 0, 0, -1, 1021), (4, 0, -1, 1, 833),
        (0, 0, 1, -3, 777), (4, 0, -2, 1, 671), (2, 0, 0, -3, 607),
        (2, 0, 2, -1, 596), (2, -1, 1, -1, 491), (2, 0, -2, 1, -451),
        (0, 0, 3, -1, 439), (2, 0, 2, 1, 422), (2, 0, -3, -1, 421),
        (2, 1, -1, 1, -366), (2, 1, 0, 1, -351), (4, 0, 0, 1, 331),
        (2, -1, 1, 1, 315), (2, -2, 0, -1, 302), (0, 0, 1, 3, -283),
        (2, 1, 1, -1, -229), (1, 1, 0, -1, 223), (1, 1, 0, 1, 223),
        (0, 1, -2, -1, -220), (2, 1, -1, -1, -220), (1, 0, 1, 1, -185),
        (2, -1, -2, -1, 181), (0, 1, 2, 1, -177), (4, 0, -2, -1, 176),
        (4, -1, -1, -1, 166), (1, 0, 1, -1, -164), (4, 0, 1, -1, 132),
        (1, 0, -1, -1, -119), (4, -1, 0, -1, 115), (2, -2, 0, 1, 107),
    ]
}
