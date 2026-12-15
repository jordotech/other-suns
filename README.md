# Other Suns

A star map and orrery of the known exoplanets. Fly through the host stars and open a system to watch its planets orbit.

**Try it:** https://jordotech.github.io/other-suns/

## Run it

```bash
python3 -m http.server 8000 --directory Orrery
```

Then open http://localhost:8000. There is no build step and nothing to install.

## Test it

Needs Node.js 18 or later.

```bash
node --test Orrery/orbit.test.js
```

## iOS app

A native SwiftUI version of the web star map for iPhone and iPad. It reads the same `Orrery/planets.csv` and `Orrery/stars.csv` in place.

### Run it

You need Xcode 27 with an iOS 18 or later simulator, [XcodeGen](https://github.com/yonaskolb/XcodeGen), [just](https://github.com/casey/just), and Node.js 22 for the fixture tool. Run `just` to list every recipe.

```sh
just generate   # writes OtherSuns.xcodeproj from project.yml; the project is not checked in
just sim        # builds Debug, then installs and launches it on the iPhone 17e simulator
```

Or open `OtherSuns.xcodeproj` and run the **OtherSuns** scheme.

### Open on a given view

Launch arguments skip the taps, so a screenshot can show any state:

| Argument | Opens |
| --- | --- |
| `-star TRAPPIST-1` | That star's system. |
| `-planet "TRAPPIST-1 e"` | With `-star`, that planet selected. |
| `-focus TRAPPIST-1` | The galaxy, flying to that star. |
| `-dist 250` | The galaxy camera at that distance. The default is 70. |
| `-scale compressed` | Compressed scale. The default is true scale (`-scale real`). |
| `-sheet search`, `-sheet about` | That sheet over the sky. |
| `-bench 8` | A turning galaxy that prints frame times after 8 seconds. |

For example: `xcrun simctl launch <udid> com.jordotech.othersuns -star TRAPPIST-1`.

### Test it

The math lives in `OrreryKit`, a Swift package with no UI code. Its tests compare the Swift port against values that the web app's own JavaScript computes.

```sh
just test-package
```

The UI tests in `OtherSunsUITests` tap the real screen. They fly to a star, open it, and go back. `just test` runs the OrreryKit tests, then the UI tests on the iPhone 17e simulator. Run them on a simulator that no other test run is using, because two runners on one simulator interrupt each other's taps.

After you change `Orrery/orbit.js`, `Orrery/index.html` or the CSVs, regenerate the fixture and run the tests again:

```sh
node tools/fixtures.mjs > OrreryKit/Tests/OrreryKitTests/web.json
```

To measure frame times, run `tools/bench.sh <udid>`. It builds Release, then turns the galaxy at camera distances 70 and 250 and prints the frame intervals and Canvas draw times. It measures true scale; set `SCALE=compressed` for the other.

### Ship it to TestFlight

`just testflight` uploads a clean, pushed branch to internal TestFlight from this Mac. `just release` does the same from main, bumps the version, and records the build. Both need the App Store Connect key in `.env`; see `.env.example` and [docs/release-checklist.md](docs/release-checklist.md).

### Where things are

- `OrreryKit/Sources/OrreryKit/Catalog.swift` loads the stars and planets.
- `OrreryKit/Sources/OrreryKit/Scale.swift` holds every rule that differs between true and compressed scale: where a flight ends, the zoom range and the ruler's words.
- `OrreryKit/Sources/OrreryKit/Orbit.swift` holds the Kepler orbits, the flight easing and the system warp.
- `OrreryKit/Sources/OrreryKit/Galaxy.swift` lays out a frame and decides what a tap means.
- `OrreryKit/Sources/OrreryKit/Facts.swift` writes the plain sentences in the bottom sheet.
- `OtherSuns/Sky.swift` is the one view model. It owns the place, camera, clock and sheets.
- `OtherSuns/Renderer.swift` draws a frame into a SwiftUI `Canvas`.
- `OtherSuns/SkyView.swift` holds the gestures, the buttons and the sheet routing.

## Data

`Orrery/planets.csv` is a snapshot of the Planetary Systems Composite Parameters table (`pscomppars`), downloaded in December 2026. To refresh it:

```bash
curl -fsS -o Orrery/planets.csv "https://exoplanetarchive.ipac.caltech.edu/TAP/sync?query=select+pl_name,hostname,pl_orbper,pl_orbsmax,pl_orbeccen,pl_orbincl,pl_orblper,pl_orbtper,pl_tranmid,pl_rade,pl_eqt,sy_dist,ra,dec,st_teff,st_rad,st_mass,disc_year,discoverymethod+from+pscomppars+order+by+hostname,pl_name&format=csv"
```

The archive has no entry for the Sun, so `orbit.js` holds the eight Solar System planets, from NASA JPL's approximate orbital elements.

The composite table mixes values from different studies, some of them calculated, so do not cite them as research figures.

This research has made use of the NASA Exoplanet Archive, which is operated by the California Institute of Technology, under contract with the National Aeronautics and Space Administration under the Exoplanet Exploration Program.

## What is simplified

- Orbits are drawn flat and face-on.
- Galaxy distances are compressed and orbits enlarged, unless True scale is on.
- Planets with no timing data get a made-up starting position, marked with a dashed orbit.

## Stars without planets

`Orrery/stars.csv` is built from the Yale Bright Star Catalog as packaged by [frostoven/BSC5P-JSON-XYZ](https://github.com/frostoven/BSC5P-JSON-XYZ), licensed [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), reduced to name, position, distance and spectral type:

```sh
python3 -I tools/build-stars.py BSC5P-JSON-XYZ/catalogs Orrery/stars.csv
```

## License

The code is under the [MIT License](LICENSE). The planet data comes from the NASA Exoplanet Archive and is not covered by it.
