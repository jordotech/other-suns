# Solar System Close-ups Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Opening any of the Sun's eight planets shows it as a cartoon ball filling the view, lit and turned as it really is, and zooming out brings in its moons.

**Architecture:** `OrreryKit` works out size, opening zoom, opening angle and the planet's axes; it knows nothing about drawing. `Renderer` hands those to one SwiftUI shader that wraps a flat map round a ball inside the existing `Canvas`. The maps are PNGs made by one script.

**Tech Stack:** Swift 6, SwiftUI `Canvas` and `ShaderLibrary`, Metal, Swift Testing, XCTest UI tests; Python with numpy and Pillow for the map script only.

**Spec:** [docs/superpowers/specs/2026-12-26-close-ups-design.md](../specs/2026-12-26-close-ups-design.md), step 1 of its "Order". Generic planets and stars get their own plans.

## Global Constraints

- iOS 18.0; no new app dependencies; strict concurrency stays on.
- Work on `feat/close-ups` in `/Users/admin/dev/stars-close-ups`. No merge, no TestFlight.
- System view and galaxy dots do not change. Moon dots keep their present size.
- Three flat tones of light, a thin rim, a soft glow.
- Turning is held at one turn every 4 seconds; light stays correct.
- Downloads (Metal toolchain, map sources) each need Jordan's yes, with name, source and size where known.
- Run the tests near a change while working (`swift test --filter`), the whole kit suite before each commit.

## Review Focus

1. A place saved before this change, or a searched moon: it opens at its own saved zoom with the moon in sight, not inside a close-up. (Task 2)
2. Going back from a close-up: the system is not left zoomed 9 times in, or turned. (Task 2)
3. The clock at its fastest, paused, or running backwards: the ball never strobes, stops when paused, and turns the right way. (Task 3)
4. iPad, landscape and a tall facts sheet: the close-up still fits its space, Saturn's rings included. (Task 1)
5. A moon behind the planet: neither its name nor a tap reaches through. (Task 1)

---

### Task 1: Planet size grows with zoom

**Files:**
- Modify: `OrreryKit/Sources/OrreryKit/Galaxy.swift` (`planetView`, `opensPlanetView`, `PlanetViewLayout`), `OrreryKit/Sources/OrreryKit/MoonOrbit.swift:156` (`planetShare`)
- Modify: `OtherSuns/Renderer.swift` (`drawPlanetLabels`)
- Test: `OrreryKit/Tests/OrreryKitTests/PlanetViewTests.swift`

**Interfaces:**
- Produces: `public func planetShare(of planet: String) -> Double` (Saturn 0.4, else 0.6), replacing the constant; `public func openingZoom(of planet: String) -> Double`; `public let saturnRings = 1.24...2.27` (in planet radii); `PlanetViewLayout.hides(_ mark: MoonMark) -> Bool`.

- [ ] **Step 1: Write the failing tests**

```swift
private let shapes = [phone, Viewport(width: 1024, height: 1366, top: 24, bottom: 150), Viewport(width: 844, height: 390, top: 0, bottom: 21)]
@Test(arguments: shapes)
func aPlanetOpensFillingTheView(_ vp: Viewport) throws {
    for name in ["Mercury", "Venus", "Earth", "Mars", "Jupiter", "Uranus", "Neptune"] {
        let view = try #require(pvGalaxy.planetView(opened(name), vp)) // `opened`: zoom is openingZoom(of: name)
        #expect(abs(view.planetRadius - vp.systemRadius) < 0.5)
    }
    let saturn = try #require(pvGalaxy.planetView(opened("Saturn"), vp))
    #expect(abs(saturn.planetRadius * 2.27 - 1.2 * vp.systemRadius) < 0.5)
}
@Test func zoomedOutAPlanetIsAsBigAsItsOrbitAllows()   // Earth, zoom 1: planetRadius == 0.6 * 0.18 * systemRadius
@Test func moonDotsDoNotGrowWithTheCloseUp()           // Jupiter: every mark.radius at openingZoom <= its radius at zoom 2
@Test func aMoonBehindThePlanetIsHidden()              // extend aMoonCrossingThePlanetsFace...: view.hides(io) == (io.depth < 0) inside the disk
```

Change `onlyPlanetsWithMoonsOpenAPlanetView`: Mercury and Venus now open; `Host b` still does not. Change `planetViewNeedsAMoonPlanetActuallyPicked` and the Mercury tap in `tappingAPlanetWithMoons...` to match. `aPlanetStaysWellInsideItsNearestMoonsOrbitAtEveryZoom` uses `planetShare(of: name)` and must otherwise pass untouched.

- [ ] **Step 2:** Run `cd OrreryKit && swift test --filter PlanetView`. Expected: the new tests fail.
- [ ] **Step 3: Implement.** `planetRadius = planetShare(of:) * 0.18 * radius`, no cap. Dots: `dotScale = 1.6 * min(full, planetRadius) / full`, with today's `full`. `openingZoom` is `1 / (share * 0.18)`; for Saturn `1.2 / 2.27 / (0.4 * 0.18)`. `opensPlanetView` is true for every planet of `"Sun"`. The tap test and `drawPlanetLabels` both use `hides`.
- [ ] **Step 4:** Run `swift test`. Expected: all pass.
- [ ] **Step 5:** Commit: `feat: Let a planet fill its own view, and shrink as you zoom out`

### Task 2: Open close, on the day side, and go back cleanly

**Files:**
- Modify: `OtherSuns/OtherSunsApp.swift` (launch flag), `OtherSuns/Sky.swift` (`.openPlanet` in `tap`, `back`, `land`, `open`, recenter near line 209), `OrreryKit/Sources/OrreryKit/SavedLocation.swift:113,239`, `OrreryKit/Sources/OrreryKit/Ephemeris.swift`, `OtherSuns/Sheets.swift:73`
- Test: `OrreryKit/Tests/OrreryKitTests/PlanetViewTests.swift`, `SavedLocationTests.swift`, `OtherSunsUITests/OtherSunsUITests.swift`

**Interfaces:**
- Consumes: `openingZoom(of:)`.
- Produces: `Galaxy.sunward(from planet: Planet.ID, at jd: Double) -> SIMD3<Double>?` (unit, ecliptic); `Galaxy.daySide(of planet: Planet.ID, at jd: Double) -> SystemAngles?`.

- [ ] **Step 1: Write the failing tests**

```swift
@Test(arguments: ["Mercury", "Venus", "Earth", "Mars", "Jupiter", "Saturn", "Uranus", "Neptune"])
func aPlanetOpensOnItsDaySideNorthUp(_ name: String) throws {
    for day in stride(from: 0.0, to: 400, by: 40) {
        let jd = 2461401 + day, angles = try #require(pvGalaxy.daySide(of: name, at: jd))
        let sun = angles.apply(try #require(pvGalaxy.sunward(from: name, at: jd)))
        #expect(sun.z > 0.7 && sun.z < 0.95)              // lit, with some night showing
        #expect(angles.apply([0, 0, 1]).y > 0.9)          // ecliptic north is up
    }
}
@Test func aPlanetFromSearchLandsCloseUpAndAMoonFromSearchLandsWithTheMoonInSight() // Earth: zoom == openingZoom; Io: zoom == 1
@Test func aPlanetSavedEarlierKeepsItsZoom()                                         // saved with zoom 1 -> landing.zoom == 1
```

UI test `testAPlanetOpensCloseUpAndZoomsOutToItsMoons`: start with `-forget -star Sun -planet Jupiter -close`, pinch out until "Io" can be tapped, tap it, see "Moon of Jupiter", go back twice, and check the system shows its planets.

- [ ] **Step 2:** Run the kit tests by filter. Expected: fail.
- [ ] **Step 3: Implement.** Opening a planet stores the system's `(tilt, spin, roll, zoom)`, then takes `daySide` and `openingZoom`; `back` restores them. `land` sets only the zoom of the view it lands in and leaves the other at 1. The launch flag `-close`, with `-star Sun -planet NAME`, opens that planet's own view, for screenshots and timing. Recenter in a planet view returns to `daySide` and `openingZoom`. New saves from search use `openingZoom`; moons use 1. A planet with moons says: "Zoom out to see them around it. Tap one for its facts."
- [ ] **Step 4:** Run `swift test`, then the one UI test on iPhone 17e with `-only-testing`. Expected: pass.
- [ ] **Step 5:** Commit: `feat: Open planets close up, on their day side`

### Task 3: Which way a planet faces

**Files:**
- Create: `OrreryKit/Sources/OrreryKit/Globe.swift`; Test: `OrreryKit/Tests/OrreryKitTests/GlobeTests.swift`
- Modify: `OrreryKit/Sources/OrreryKit/MoonOrbit.swift` (its pole-to-ecliptic turn becomes shared), `Galaxy.swift` (`Snapshot` gains `pace: Double = 0`, days a second, 0 when paused, and `seconds: Double = 0`), `OtherSuns/Sky.swift` (`snapshot` fills them)

**Interfaces:**
- Produces: `public struct GlobeAxes: Sendable { public let prime, east, north: SIMD3<Double> }` (ecliptic, unit); `public func globeAxes(of planet: String, at jd: Double, pace: Double = 0, seconds: Double = 0) -> GlobeAxes?`

IAU values (WGCCRE 2015, Archinal et al. 2018; check each against the report): pole RA, Dec; prime meridian W0 + rate x days from J2000, degrees. W is measured along the equator from RA = pole RA + 90.

| | RA | Dec | W0 | rate |
|---|---|---|---|---|
| Mercury | 281.0103 | 61.4155 | 329.5988 | 6.1385108 |
| Venus | 272.76 | 67.16 | 160.20 | -1.4813688 |
| Earth | 0 | 90 | 190.147 | 360.9856235 |
| Mars | 317.681 | 52.887 | 176.630 | 350.891982 |
| Jupiter | 268.057 | 64.495 | 284.95 | 870.536 |
| Saturn | 40.589 | 83.537 | 38.90 | 810.7939024 |
| Uranus | 257.311 | -15.175 | 203.81 | -501.1600928 |
| Neptune | 299.36 | 43.46 | 249.978 | 541.1397757 |

- [ ] **Step 1: Write the failing tests**

```swift
@Test func theSunIsOverTheRightPlaceOnEarth() throws {
    // 2026-12-26 16:18 UTC: over 23.3 S, 64.3 W.
    let axes = try #require(globeAxes(of: "Earth", at: 2461401.1798)), sun = try #require(pvGalaxy.sunward(from: "Earth", at: 2461401.1798))
    #expect(abs(asin((sun * axes.north).sum()) * 180 / .pi + 23.3) < 0.5)
    #expect(abs(atan2((sun * axes.east).sum(), (sun * axes.prime).sum()) * 180 / .pi + 64.3) < 1.5)
}
@Test func axesAreSquareAndRightHanded()        // all eight: unit length, dots < 1e-9, cross(prime, east) == north
@Test func aFastClockTurnsAPlanetOnceEveryFourSeconds() // Jupiter, pace 100: seconds 0 and 4 match, 0 and 1 are 90 degrees apart
@Test func aFastClockBackwardsTurnsItBackwards()        // pace -100: the 1 second turn has the opposite sign
@Test func aPausedClockHoldsItStill()                   // pace 0: seconds makes no difference
```

- [ ] **Step 2:** `swift test --filter Globe`. Expected: fails to build, `globeAxes` missing.
- [ ] **Step 3: Implement.** When `abs(pace * rate / 360) > 0.25`, the angle is `W0 + 90 * seconds`, signed by `pace * rate`. The picture may jump as the clock crosses that speed; note it with a `shortcut:` comment.
- [ ] **Step 4:** `swift test`. Expected: all pass, moon positions unchanged.
- [ ] **Step 5:** Commit: `feat: Work out which way each planet faces`

### Task 4: The maps

**Files:**
- Create: `tools/build-planet-maps.py` (uv script header: numpy, pillow), `OtherSuns/Assets.xcassets/Planets/<Name>.imageset` for the eight planets
- Delete: `docs/superpowers/specs/close-ups/spike-solar.py`
- Modify: `OtherSuns/Sheets.swift` (About credits)

**Interfaces:**
- Produces: images named `Mercury` ... `Neptune` inside a namespaced `Planets` folder, so `Image("Planets/Earth")`. 2048 x 1024, longitude -180 at the left, north at the top, no alpha.

- [ ] **Step 1:** Find one global map each for Mercury (USGS, MESSENGER), Earth (NASA Blue Marble, 5400 x 2700 JPEG), Mars (USGS, Viking) and Jupiter (NASA/JPL, Cassini). Record URL, size, licence and credit. **Stop and ask Jordan before downloading.**
- [ ] **Step 2: Write the script's self-check** (`--check`, asserts, run before writing files): Earth is land at (20 E, 0), (100 W, 45 N), (133 E, 25 S) and sea at (30 W, 0), (150 W, 0); Mars is darker at Syrtis Major (70 E, 10 N) than at Arabia (20 E, 20 N); Jupiter is redder at 22 S within the Great Red Spot than at 22 S on the far side; left and right edges differ no more than neighbouring columns do; all eight files together are under 1 MB.
- [ ] **Step 3: Implement.** Blur, then reduce each traced map to 4 to 6 flat colours in the palette of `spike-solar.py`. Venus: the swirl from `spike-planets.py`. Saturn, Uranus, Neptune: bands. Sources stay out of the repo.
- [ ] **Step 4:** Run `uv run tools/build-planet-maps.py SOURCES --check`. Expected: `ok`, eight PNGs written. Look at each one.
- [ ] **Step 5:** Commit: `feat: Add cartoon maps of the eight planets`

### Task 5: Draw the ball

**Files:**
- Create: `OtherSuns/Globe.metal`
- Modify: `OtherSuns/Renderer.swift` (`drawPlanetView`)

**Interfaces:**
- Consumes: `globeAxes`, `sunward`, `SystemAngles.apply`, `saturnRings`, `Image("Planets/...")`.
- Produces: `globe(position, center, radius, prime, east, north, sun, map)`, a `[[stitchable]]` color function.

- [ ] **Step 1:** With Jordan's yes, run `xcodebuild -downloadComponent MetalToolchain`. Then `xcodebuild -showComponent MetalToolchain` says installed. Add one line about it to the README's build section.
- [ ] **Step 2: Write the shader.** Per sample: `p = (at - center) / r`, outside the unit disk is clear, `n = (p.x, -p.y, sqrt(1 - dot(p, p)))`; `u = atan2(n.east, n.prime) / 2pi + 0.5`, `v = acos(n.north) / pi`. Light `n.sun`: above 0.3 full colour, above 0 times (0.68, 0.64, 0.76), else times (0.24, 0.21, 0.36). Rim: planet's glow colour times `(1 - n.z)^2.5`. Average 4 x 4 samples when the radius is under 40 points, else 2 x 2.
- [ ] **Step 3: Draw it** in place of the planet's `dot`, over a radial glow out to 1.35 radii. Saturn's rings: three flat bands in `saturnRings`, tilted by the planet's axes, the far half before the ball and the near half after it, both between the far and near moons.
- [ ] **Step 4: Check in the simulator.** Screenshots of all eight opened, Earth at zoom 9.26, 3 and 1, and Saturn from two angles. Compare Earth with `close-ups/earth-zoom.png`. Also Party, Mono, iPad and landscape.
- [ ] **Step 5:** Run `just build-release`: the shader compiles in Release.
- [ ] **Step 6:** Commit: `feat: Draw planets as cartoon worlds up close`

### Task 6: Finish

- [ ] **Step 1:** Run the skills `update-ui-docs` and `refresh-style-guide`. About no longer says planets are always dots, and says the maps are simplified.
- [ ] **Step 2:** Run the kit suite and the UI suite, split across simulators so they run at the same time. Expected: all pass.
- [ ] **Step 3:** Add a `planet:Jupiter` case to `tools/bench.sh` (it launches `-star Sun -planet Jupiter -close`) and run it on a simulator beside the existing cases. The script cannot drive a phone, so also ask Jordan to connect an iPhone, install the Release build there and launch it with the same arguments and `-bench 8`. Expected on both: frame intervals no longer than the locked view's. If they are longer, use 2 x 2 samples everywhere and measure again.
- [ ] **Step 4:** Commit, then ask Jordan before pushing or opening a pull request.
