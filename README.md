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

You need Xcode 27 with an iOS 18 or later simulator, [XcodeGen](https://github.com/yonaskolb/XcodeGen), [just](https://github.com/casey/just), and Node.js 22 for the fixture tool. Xcode also needs its Metal toolchain, a separate 839 MB download: `xcodebuild -downloadComponent MetalToolchain`. Run `just` to list every recipe.

```sh
just generate   # writes OtherSuns.xcodeproj from project.yml; the project is not checked in
just sim        # builds Debug, then installs and launches it on the iPhone 17e simulator
```

Or open `OtherSuns.xcodeproj` and run the **OtherSuns** scheme.

### Move around

The first time, the app opens in free roam 10 AU from the Sun, with Jupiter and its moons in view, and asks you to pick your sky: **Calm**, with true star colors, or **Party**, with confetti stars that twinkle and a Sun that flares. Party colors say nothing about a star, and its giant planets and moons are drawn bigger. With Reduce Motion on, nothing twinkles. The same screen picks the controls: **Midnight**, purple and pink, or **Mono**, black and white. Any controls go with either sky. A guide of six cards follows, which you can skip; the **?** in the menu opens it any time and puts you back where you were. Opening `othersuns://welcome` shows the first launch again.

After that, the app opens on the solar system, with its planets moving. Tap **Galaxy**, then **Roam**, for free roam. Free roam is always true scale.

- Drag with one finger to look around. The sky moves with your finger and never spins under it, so after a long look about you may be tilted; twist two fingers to level out.
- Spread two fingers to move the way you face, and pinch to move back. Each step is a share of the distance to the nearest star, so you slow down beside a star and speed up in the empty space between them.
- Tap a star or the Sun's ring to fly there, or find a star, planet or moon in Search and choose Warp or Fly. A star more than 100 light years away asks first, as in "Go to TOI-2025?". Tapping a planet you are passing, or one of its moons, opens its system on it, never a star behind it, and the tag under the center cross names that planet too. The view then locks on that star: a banner says which star you are viewing, the view circles it, pinching zooms, and the ruler, zoom slider and scale switch appear. Tap the star again, its orbits, or **Tap to open** under it to open its system; a tap there never flies to a background star behind the orbits.
- Tap one of the Sun's planets in its system to see it close up, on its day side. Zoom out for its moons, and tap one for its facts. Going back leaves the system turned and zoomed as it was.
- Tap **Roam**, the pink outlined button beside the banner, to float free again from exactly where you are. Back from a system returns to the locked view of its star.
- The bar at the foot of the screen holds **Saved locations** (the heart), **Home**, **Preferences** (the gear), the guide (**?**), and in free roam **Navigate**. Home flies to the Sun and locks the view on it, from wherever you are. Preferences holds the choice of Calm or Party, and a switch for each thing Party adds (confetti colors, twinkling stars, flares and sparkles, big glowing planets): picking Calm or Party sets all four, and changing one makes your own mix. Confetti colors and Color by planets turn each other off. It also holds the web app's sky options: **Stars to show** (all stars, with planets, or no known planets) and **Color by planets** (turquoise for stars with planets, purple for none known, with a legend). They apply to the galaxy and to free roam, and are kept on the device. **Controls** picks Midnight or Mono, which changes only the colors of the buttons, menus, bars, orbit lines and the sky's background. The Sun, a trip's destination, and the star you are viewing always show, whatever the filter says.

### Travel

Pinching walks. The speed lever is the train.

- In free roam, the Navigate panel is open above the bottom bar. The **Navigate** button hides it, and it opens again each time you come back to free roam.
- The **speed lever** runs from -40 light years a second at the left, through a dead zone at the center zero marker for stopped, to +40 at the right. Just outside the dead zone it is 1 AU a second. It is logarithmic each way, so each part of its length speeds up by the same ratio. The speed is written above it, as in "3 light years per second" or "3 light years per second, backwards". With no destination, pushing the lever forward moves you the way you face, and pulling it below center backs you up, away from where you face. You can still look around while moving either way.
- **Where to?** lists your saved locations, with how far each is from here. Choose one and the view turns to face it. Push the lever forward and the trip starts. The panel shows how far there is still to go, with enough decimals that the number visibly counts down at any speed. You can still look around, and pinch to walk, while you travel. The trip keeps heading for the destination. Pulling the lever below center cancels the destination and backs you up instead.
- **Stop here** shows above the bottom bar whenever you are moving, with or without a destination, and with the panel open or closed. It halts in half a second while the lever slides back to center zero. On a trip, **Resume trip** then turns you back toward the destination at the speed you had, and **Cancel trip** leaves you floating where you are. Moving the lever after stopping also cancels the trip. With no destination there is nothing to resume: you just stop, and can push the lever either way.
- Near the destination the trip slows down, so it never overshoots. It ends where the view you saved is, then turns to that view in the locked view, with the "Viewing" banner and Roam. A saved planet of the Sun opens close up; one of another star opens its system.

### Save a place

- A small flat heart sits immediately left of the object's name: by the facts panel's title — a moon, a planet, the star whose system is open, or a non-star such as a cluster — and by a circled star's name on the sky once you are close to it, where a tap on the star opens it. From farther away there is no heart by the star's name: fly in to save it from there. Tap the heart to save that place with the view you have of it. The heart fills in pink. Tap it again to forget the place.
- Tap the heart in the bottom bar to open **Saved locations**. The list shows each place, newest first, with how far it is from you and from home, as in "950 light years from you · 1,200 light years from home"; the Sun's row says "Home". A saved planet measures from its star. **Fly to** flies there and ends on the view you saved. A saved planet opens its system with the planet picked, and a star saved from its system opens that system again. **Remove** forgets the place.
- In free roam, **Save**, with the map pin, in the Navigate panel keeps exactly where you are: the place, the way you face, the date and the speed of time. Pins are listed with the hearts. The **⋯** beside each saved place holds **Share** and **Remove**, and for a pin **Rename**.
- **Share** sends a saved place as a link. The link holds all of it, a pin's name included, after the `#`, so there is no server and nothing is uploaded; anyone with the link can read it, and it cannot be taken back. It opens a page on the web site (`Orrery/open.html`), whose **Open in Other Suns** button opens the app on that exact view. **Save** there keeps it.
- Saved places stay on this device, in files in the app's Application Support folder. There is no account, and nothing leaves the device unless you share it.

### Open on a given view

Launch arguments skip the taps, so a screenshot can show any state:

| Argument | Opens |
| --- | --- |
| `-star TRAPPIST-1` | That star's system. |
| `-planet "TRAPPIST-1 e"` | With `-star`, that planet selected. |
| `-close` | With `-star Sun -planet Earth`, that planet close up. Only the Sun's planets have a close-up. |
| `-focus TRAPPIST-1` | Flying to that star, then the locked view of it. |
| `-dist 250` | Free roam starting that far from the Sun, or with `-focus`, the locked view at that distance. |
| `-scale compressed` | With `-focus` or `-star`, compressed scale once the flight is over. The default is true scale (`-scale real`). |
| `-roam` | With `-focus`, free roam beside that star once the flight is over. |
| `-pose -10,0,0,0,0` | Free roam with the eye at x, y, z parsecs from the Sun, facing yaw and pitch degrees. |
| `-viewpoint '{…}'` | Free roam as that viewpoint has it: the eye's place and facing, the date, and the speed of time. |
| `-debug` | The eye's place and facing under the buttons, written as `-pose` takes them, and the viewpoint as `-viewpoint` takes it. |
| `-lever 0.5` | Free roam with the speed lever at that position, from -1, full backwards, through 0 at the center, to 1, full forward. `-lever -0.5` backs you up. |
| `-sheet search`, `-sheet about`, `-sheet saved`, `-sheet preferences` | That sheet over the sky. |
| `-welcome` | The first launch: the choice of sky, then the guide. |
| `-guide 3` | The guide at that card, 1 to 6. |
| `-look party` | The party sky, or `calm`. |
| `-mix 11` | Your own mix, added up: 1 confetti colors, 2 twinkling, 4 flares, 8 big planets. While this or `-look` is set, the switches in Preferences do not change it. |
| `-controls mono` | Black and white controls, or `midnight`. Unlike `-look`, Preferences can still change it until the app quits. |
| `-forget` | Saved places kept in memory only: none at launch, and none left behind. The UI tests use it. |
| `-bench 8` | Prints frame times after 8 seconds while the view turns. |

For example: `xcrun simctl launch <udid> com.jordotech.othersuns -star TRAPPIST-1`. To reopen a view from a screenshot taken with `-debug`, pass its readout: `-pose 0,0,-20,0,0`.

### Test it

The math lives in `OrreryKit`, a Swift package with no UI code. Its tests compare the Swift port against values that the web app's own JavaScript computes.

```sh
just test-package
```

The UI tests in `OtherSunsUITests` tap the real screen. They look around and walk in free roam, fly to a star, open it, go back, and roam again. They save a star and a planet with the heart, check that a star seen from far away has no heart until you fly in, fly back to them from free roam, and remove them. Navigate is open when they enter free roam; they hide and reopen it, move with the lever alone forwards and backwards, stop while cruising, travel from the Sun to a saved TRAPPIST-1, stop, resume and cancel on the way, and arrive in its locked view. The trips run at real speed: the arrival takes a few seconds at the top of the lever. `just test` runs the OrreryKit tests, then the UI tests on the iPhone 17e simulator. Run them on a simulator that no other test run is using, because two runners on one simulator interrupt each other's taps.

After you change `Orrery/orbit.js`, `Orrery/index.html` or the CSVs, regenerate the fixture and run the tests again:

```sh
node tools/fixtures.mjs > OrreryKit/Tests/OrreryKitTests/web.json
```

To measure frame times, run `tools/bench.sh <udid>`. It builds Release, then circles the Sun in the locked view at camera distances 70 and 250 and at 1.5e-5, where it arrives, and looks side to side in free roam, standing still and with the speed lever at the top (`lever:1`, +40 light years a second forwards). A case such as `lever:0.5` sets the lever elsewhere on its -1 to 1 travel, and `lever:-1` measures full backwards. A lever case also prints how fast the eye went along its path against what the lever says. It prints the frame intervals and the sky's Canvas draw times. The locked view runs at true scale; set `SCALE=compressed` for the other.

### Ship it to TestFlight

`just testflight` uploads a clean, pushed branch to internal TestFlight from this Mac. `just release` does the same from main, bumps the version, and records the build. Both need the App Store Connect key in `.env`; see `.env.example` and [docs/release-checklist.md](docs/release-checklist.md).

### Where things are

- `OrreryKit/Sources/OrreryKit/Catalog.swift` loads the stars and planets.
- `OrreryKit/Sources/OrreryKit/Scale.swift` holds every rule that differs between true and compressed scale: where a flight ends, the zoom range and the ruler's words. It also writes the saved list's distances and the trip countdown.
- `OrreryKit/Sources/OrreryKit/Orbit.swift` holds the Kepler orbits, the flight easing and the system warp.
- `OrreryKit/Sources/OrreryKit/Camera.swift` holds the free roam eye (`Pose`) and the locked view's camera, which circles a star.
- `OrreryKit/Sources/OrreryKit/Galaxy.swift` holds the three places a viewer can be (`Place`: free roam, locked on a star, or inside a system). It lays out a frame, decides what a tap means, and walks the free roam eye.
- `OrreryKit/Sources/OrreryKit/Trip.swift` holds the speed lever (`Lever`) and a trip (`Trip`): traveling, halting, stopped or arrived, and where the eye is any time later.
- `OrreryKit/Sources/OrreryKit/SavedLocation.swift` holds a saved place (`SavedLocation`: the object and the view of it) and the store that keeps them on the device (`Favorites`).
- `OrreryKit/Sources/OrreryKit/Facts.swift` writes the plain sentences in the bottom sheet.
- `OtherSuns/Preferences.swift` is the Preferences sheet behind the gear: the sky options, kept on the device.
- `OtherSuns/Welcome.swift` holds the first launch: the choice of sky, and the guide's cards.
- `OtherSuns/Theme.swift` holds the colors: `Theme` for the controls, Midnight or Mono, and `World` for what is in the sky.
- `OrreryKit/Sources/OrreryKit/Globe.swift` works out which way each of the Sun's planets faces, and `OtherSuns/Globe.metal` wraps its flat map round a ball.
- `OtherSuns/Party.swift` holds the party look and the effects it is made of: confetti colors, twinkling, flares and big planets.
- `OtherSuns/Sky.swift` is the one view model. It owns the place, the trip, the clock, the saved places and the sheets.
- `OtherSuns/Heart.swift` is the flat save heart left of an object's name.
- `OtherSuns/Renderer.swift` draws a frame into a SwiftUI `Canvas`.
- `OtherSuns/SkyView.swift` holds the gestures, the buttons and the sheet routing.

## Data

`Orrery/planets.csv` is a snapshot of the Planetary Systems Composite Parameters table (`pscomppars`), downloaded in December 2026. To refresh it:

```bash
curl -fsS -o Orrery/planets.csv "https://exoplanetarchive.ipac.caltech.edu/TAP/sync?query=select+pl_name,hostname,pl_orbper,pl_orbsmax,pl_orbeccen,pl_orbincl,pl_orblper,pl_orbtper,pl_tranmid,pl_rade,pl_eqt,sy_dist,ra,dec,st_teff,st_rad,st_mass,disc_year,discoverymethod+from+pscomppars+order+by+hostname,pl_name&format=csv"
```

The archive has no entry for the Sun, so `orbit.js` holds the eight Solar System planets, from NASA JPL's approximate orbital elements.

`Orrery/moons.csv` holds the Solar System's 460 known moons — mean orbital elements, radius where JPL lists one, discoverer and year — built from JPL Solar System Dynamics' satellite tables (see [docs/moon-data-sources.md](docs/moon-data-sources.md)). To refresh it:

```sh
python3 -I tools/build-moons.py Orrery/moons.csv
```

In the app the planets' orbits also drift, by JPL's 3000 BC to AD 3000 elements, and our Moon follows the ELP2000-82 lunar theory as shortened by Jean Meeus (coefficients from Astropy, whose license is in `LunarSeries.swift`). `EphemerisTests` holds them to JPL Horizons and to NASA's eclipse tables, 585 BC to AD 2954. The web app still uses fixed orbits.

The other 40 moons with a listed radius around the drawn planets are placed from orbits fitted to JPL Horizons for 2000-2050, not from the table. `MoonAccuracyTests` holds them within 2° (4° for Nereid, Epimetheus, Atlas, Prometheus and Pandora) of Horizons. To refit:

```bash
python3 -I tools/fit-moons.py OrreryKit/Sources/OrreryKit/MoonFits.swift
```

NASA/JPL Solar System Dynamics. Data retrieved on 2026-12-17. Planetary Satellite Mean Elements, Planetary Satellite Physical Parameters, and Planetary Satellite Discovery Circumstances. https://ssd.jpl.nasa.gov — public domain; columns selected and joined, as noted in the file header. Mean elements describe an orbit's shape and orientation, not an ephemeris. There are no confirmed exomoons, so these are all the known moons there are.

The close-up maps in `OtherSuns/Assets.xcassets/Planets` are cartoons made by one script. Mercury, Earth, Mars and Jupiter are traced from NASA and USGS images, which are named in the script and not kept here; the other four are drawn from their colors. To remake them, put the four images in a folder and run:

```bash
uv run tools/build-planet-maps.py FOLDER
```

The composite table mixes values from different studies, some of them calculated, so do not cite them as research figures.

This research has made use of the NASA Exoplanet Archive, which is operated by the California Institute of Technology, under contract with the National Aeronautics and Space Administration under the Exoplanet Exploration Program.

## What is simplified

- Orbits are drawn flat and face-on.
- Galaxy distances are compressed and orbits enlarged, unless True scale is on.
- Planets with no timing data get a made-up starting position, marked with a dashed orbit.

## Stars without planets

`Orrery/stars.csv` is built from the Yale Bright Star Catalog as packaged by [frostoven/BSC5P-JSON-XYZ](https://github.com/frostoven/BSC5P-JSON-XYZ), licensed [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), reduced to name, position, distance, spectral type and visual magnitude:

```sh
python3 -I tools/build-stars.py BSC5P-JSON-XYZ/catalogs Orrery/stars.csv
```

## Constellations

Both CSVs end in a `con` column, the IAU constellation of each star, and `Orrery/constellations.json` holds the 88 constellations with a name, a colour that no neighbour shares, and their boundaries as J2000 right ascension and declination in degrees. Serpens is one entry with two rings, Caput and Cauda. The rings run counter-clockwise as seen on the sky and do not repeat their first point; Ursa Minor's and Octans's ring circles a pole. Both come from the IAU boundaries in [`tools/iau-boundaries`](tools/iau-boundaries/README.md). Run this after refreshing either CSV, then its check:

```sh
python3 -I tools/build-constellations.py
python3 -I tools/test-constellations.py
```

## License

The code is under the [MIT License](LICENSE). The planet data comes from the NASA Exoplanet Archive and is not covered by it.
