---
name: refresh-style-guide
description: Update Other Suns' HTML style guide and affected screen captures to match the latest shipped or in-progress iOS UI changes.
---

# Refresh the style guide

1. Read `CLAUDE.md` and `docs/style-guide.html`. Use the current task or any supplied PR, commit, or screen name to scope the refresh. Without a specific target, compare recent app changes and the working tree with what the guide and its screenshots show. Confirm visible differences in `OtherSuns/*.swift` (colors in `Theme.swift`, drawing in `Renderer.swift`), the dot and label colors in `OrreryKit/Sources/OrreryKit/Catalog.swift` and `Labels.swift`, and `OtherSuns/Assets.xcassets/`. The last guide commit is a starting point for the comparison, since it may have updated only one section.
2. Update the affected parts of `docs/style-guide.html`. Keep screen names, flow, button labels, interaction states, palette, and examples aligned with the app. Preserve the guide's structure and existing anchors where possible. Add a screen or component example when the current app needs one. Skip changes when the guide already matches the scoped UI.
3. For changed screens, replace stale images in `docs/screens/` with captures from the current iOS Simulator build on the device named in the guide's intro. Launch with `-forget` and the arguments shown under that screenshot in the guide (`README.md` lists every argument), and wait about 7 seconds for flights to finish. Set the status bar with `xcrun simctl status_bar <udid> override --time 9:41 --batteryState charged --batteryLevel 100` and `clear` it afterwards. Capture with `xcrun simctl io <udid> screenshot`, then `sips --resampleWidth 603`. Keep filenames where practical and update captions, alt text, and image dimensions to match. If Simulator access is unavailable, update the verified HTML and identify the screenshots that still need recapture.
4. Render the guide in a browser and check the edited sections, images, and anchors, including phone width. If a preview is unavailable, verify local links and assets from the source and report the preview gap.
5. Return the changed sections, screenshots, and verification. Keep edits scoped to the guide and its assets. Commit or publish only when requested.
