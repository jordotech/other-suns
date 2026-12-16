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

### Move around

The app starts in free roam, outside the star cloud and looking at the Sun. Free roam is always true scale.

- Drag with one finger to look around. The sky moves with your finger.
- Spread two fingers to move the way you face, and pinch to move back. Each step is a share of the distance to the nearest star, so you slow down beside a star and speed up in the empty space between them.
- Tap a star or the Sun's ring to fly there, or choose a star in Search. The view then locks on that star: a banner says which star you are viewing, the view circles it, pinching zooms, and the ruler, zoom slider and scale switch appear. Tap the star again to open its system.
- Tap **Roam**, the pink outlined button beside the banner, to float free again from exactly where you are. Back from a system returns to the locked view of its star.
- The bar at the foot of the screen holds the menu and **Home**. Home flies to the Sun and locks the view on it, from wherever you are.

### Travel

Pinching walks. The speed lever is the train.

- In free roam, the **Navigate** button in the bottom bar opens a panel above it. Tap it again to close the panel.
- The **speed lever** runs from a notch for stopped, at the left, to 20 light years a second. Just off the notch it is 1 AU a second. It is logarithmic, so each part of its length speeds up by the same ratio. The speed is written above it, as in "3 light years per second". With no destination, the lever moves you the way you face.
- **Where to?** lists your saved locations, with how far each is from here. Choose one and the view turns to face it. Move the lever off the notch and the trip starts. The panel shows how far there is still to go. You can still look around, and pinch to walk, while you travel. The trip keeps heading for the destination.
- **Stop here** shows above the bottom bar while a trip is under way, with the panel open or closed. It halts in half a second and puts the lever in the notch. Then **Resume trip** turns you back toward the destination at the speed you had. **Cancel trip** leaves you floating where you are. Moving the lever after stopping also cancels the trip.
- Near the destination the trip slows down, so it never overshoots. It ends where the view you saved is, then turns to that view in the locked view, with the "Viewing" banner and Roam. A saved planet opens its system.
- **Lock position** locks the view on the star nearest you. You stay where you are, and the view turns to face that star.

### Save a place

- A heart floats beside the star the view is locked on once you are close to it, where a tap on the star opens it, and beside the planet you pick in a system. From farther away there is no heart: fly in to save a star. Tap the heart to save that place with the view you have of it. The heart fills in. Tap it again to forget the place.
- Open **Saved locations** from the menu. The list shows each place, newest first, with how far away it is. **Fly to** flies there and ends on the view you saved. A saved planet opens its system with the planet picked. **Remove** forgets the place.
- Saved places stay on this device, in a file in the app's Application Support folder. There is no account and nothing is sent anywhere.

### Open on a given view

Launch arguments skip the taps, so a screenshot can show any state:

| Argument | Opens |
| --- | --- |
| `-star TRAPPIST-1` | That star's system. |
| `-planet "TRAPPIST-1 e"` | With `-star`, that planet selected. |
| `-focus TRAPPIST-1` | Flying to that star, then the locked view of it. |
| `-dist 250` | Free roam starting that far from the Sun, or with `-focus`, the locked view at that distance. The default is 70. |
| `-scale compressed` | With `-focus` or `-star`, compressed scale once the flight is over. The default is true scale (`-scale real`). |
| `-roam` | With `-focus`, free roam beside that star once the flight is over. |
| `-pose -10,0,0,0,0` | Free roam with the eye at x, y, z parsecs from the Sun, facing yaw and pitch degrees. |
| `-debug` | The eye's place and facing under the buttons, written as `-pose` takes them. |
| `-lever 0.5` | Free roam with the speed lever at that position, from 0, the notch, to 1, the top, so you move the way you face. |
| `-sheet search`, `-sheet about`, `-sheet saved` | That sheet over the sky. |
| `-forget` | Saved places kept in memory only: none at launch, and none left behind. The UI tests use it. |
| `-bench 8` | Prints frame times after 8 seconds while the view turns. |

For example: `xcrun simctl launch <udid> com.jordotech.othersuns -star TRAPPIST-1`. To reopen a view from a screenshot taken with `-debug`, pass its readout: `-pose 0,0,-20,0,0`.

### Test it

The math lives in `OrreryKit`, a Swift package with no UI code. Its tests compare the Swift port against values that the web app's own JavaScript computes.

```sh
just test-package
```

The UI tests in `OtherSunsUITests` tap the real screen. They look around and walk in free roam, fly to a star, open it, go back, and roam again. They save a star and a planet with the heart, check that a star seen from far away has no heart until you fly in, fly back to them from free roam, and remove them. They open Navigate, move with the lever alone, travel from the Sun to a saved TRAPPIST-1, stop, resume and cancel on the way, arrive in its locked view, and lock on the nearest star. The trips run at real speed: the arrival takes about 7 seconds at the top of the lever. `just test` runs the OrreryKit tests, then the UI tests on the iPhone 17e simulator. Run them on a simulator that no other test run is using, because two runners on one simulator interrupt each other's taps.

After you change `Orrery/orbit.js`, `Orrery/index.html` or the CSVs, regenerate the fixture and run the tests again:

```sh
node tools/fixtures.mjs > OrreryKit/Tests/OrreryKitTests/web.json
```

To measure frame times, run `tools/bench.sh <udid>`. It builds Release, then circles the Sun in the locked view at camera distances 70 and 250 and at 1.5e-5, where it arrives, and looks side to side in free roam, standing still and with the speed lever at the top. A case such as `lever:0.5` sets the lever elsewhere. A lever case also prints how fast the eye went along its path against what the lever says. It prints the frame intervals, the sky's Canvas draw times, and the heart's own draw times when a heart is on screen (in the locked view close to the Sun, so at 1.5e-5). The locked view runs at true scale; set `SCALE=compressed` for the other.

### Ship it to TestFlight

`just testflight` uploads a clean, pushed branch to internal TestFlight from this Mac. `just release` does the same from main, bumps the version, and records the build. Both need the App Store Connect key in `.env`; see `.env.example` and [docs/release-checklist.md](docs/release-checklist.md).

### Where things are

- `OrreryKit/Sources/OrreryKit/Catalog.swift` loads the stars and planets.
- `OrreryKit/Sources/OrreryKit/Scale.swift` holds every rule that differs between true and compressed scale: where a flight ends, the zoom range and the ruler's words.
- `OrreryKit/Sources/OrreryKit/Orbit.swift` holds the Kepler orbits, the flight easing and the system warp.
- `OrreryKit/Sources/OrreryKit/Camera.swift` holds the free roam eye (`Pose`) and the locked view's camera, which circles a star.
- `OrreryKit/Sources/OrreryKit/Galaxy.swift` holds the three places a viewer can be (`Place`: free roam, locked on a star, or inside a system). It lays out a frame, decides what a tap means, and walks the free roam eye.
- `OrreryKit/Sources/OrreryKit/Trip.swift` holds the speed lever (`Lever`) and a trip (`Trip`): traveling, halting, stopped or arrived, and where the eye is any time later.
- `OrreryKit/Sources/OrreryKit/SavedLocation.swift` holds a saved place (`SavedLocation`: the object and the view of it) and the store that keeps them on the device (`Favorites`).
- `OrreryKit/Sources/OrreryKit/Facts.swift` writes the plain sentences in the bottom sheet and the saved list.
- `OtherSuns/Sky.swift` is the one view model. It owns the place, the trip, the clock, the saved places and the sheets.
- `OtherSuns/Heart.swift` draws the heart beside the picked star or planet.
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
