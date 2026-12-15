# Other Suns for iPhone and iPad

A native SwiftUI version of the web star map in `../Orrery`. It reads the same `planets.csv` and `stars.csv` in place.

## Run it

You need Xcode 27 with an iOS 18 or later simulator, [XcodeGen](https://github.com/yonaskolb/XcodeGen), and Node.js 22 for the fixture tool.

1. Generate the Xcode project. The project is not checked in.

   ```sh
   cd ios && xcodegen generate
   ```

2. Open `OtherSuns.xcodeproj` and run the **OtherSuns** scheme. To build from the command line instead, run this with your simulator's UDID:

   ```sh
   xcodebuild -project OtherSuns.xcodeproj -scheme OtherSuns -destination 'platform=iOS Simulator,id=<udid>' -derivedDataPath build build
   xcrun simctl install <udid> "build/Build/Products/Debug-iphonesimulator/Other Suns.app"
   xcrun simctl launch <udid> com.jordotech.othersuns
   ```

## Open on a given view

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

## Test it

The math lives in `OrreryKit`, a Swift package with no UI code. Its tests compare the Swift port against values that the web app's own JavaScript computes.

```sh
cd ios/OrreryKit && swift test
```

The UI tests in `OtherSunsUITests` tap the real screen. They fly to a star, open it, and go back. Run them on a simulator that no other test run is using, because two runners on one simulator interrupt each other's taps:

```sh
cd ios && xcodebuild test -project OtherSuns.xcodeproj -scheme OtherSuns -destination 'platform=iOS Simulator,id=<udid>' -derivedDataPath build
```

After you change `Orrery/orbit.js`, `Orrery/index.html` or the CSVs, regenerate the fixture and run the tests again:

```sh
node ios/tools/fixtures.mjs > ios/OrreryKit/Tests/OrreryKitTests/web.json
```

To measure frame times, run `ios/tools/bench.sh <udid>`. It builds Release, then turns the galaxy at camera distances 70 and 250 and prints the frame intervals and Canvas draw times. It measures true scale; set `SCALE=compressed` for the other.

## Where things are

- `OrreryKit/Sources/OrreryKit/Catalog.swift` loads the stars and planets.
- `OrreryKit/Sources/OrreryKit/Scale.swift` holds every rule that differs between true and compressed scale: where a flight ends, the zoom range and the ruler's words.
- `OrreryKit/Sources/OrreryKit/Orbit.swift` holds the Kepler orbits, the flight easing and the system warp.
- `OrreryKit/Sources/OrreryKit/Galaxy.swift` lays out a frame and decides what a tap means.
- `OrreryKit/Sources/OrreryKit/Facts.swift` writes the plain sentences in the bottom sheet.
- `OtherSuns/Sky.swift` is the one view model. It owns the place, camera, clock and sheets.
- `OtherSuns/Renderer.swift` draws a frame into a SwiftUI `Canvas`.
- `OtherSuns/SkyView.swift` holds the gestures, the buttons and the sheet routing.
