---
name: update-ui-docs
description: Check Other Suns' in-app guide cards and About screen against the current code, and fix what is out of date. Use after adding, moving, renaming or removing a control, gesture, setting, view or data source, and before a release.
---

# Update the in-app guide and About screen

These are the words the app says about itself. `docs/style-guide.html` and its screenshots belong to the `refresh-style-guide` skill.

| What | Where |
|------|-------|
| Guide cards, the first launch's "Pick your sky", ghost fingers | `OtherSuns/Welcome.swift`: `Guide.cards`, `LookChoice`, `TouchHint` |
| The view behind each card, and what glows | `Sky.turnGuide` in `Sky.swift`; `bars`, `MenuBar.lit` and `.lit(` in `SkyView.swift` |
| About (the "i" in the menu) | `AboutSheet` in `OtherSuns/Sheets.swift` |
| VoiceOver's hint for the sky | `hint` in `SkyView.swift` |
| The same facts in the repo | `README.md`: the first launch, the controls, the launch arguments, the data sources |

1. Find what changed. Use the PR, commit or feature named in the request. Otherwise read `git log -p` for `OtherSuns/`, `OrreryKit/Sources/` and the bundled data since the last commit that touched `Welcome.swift` or `AboutSheet`, plus the working tree. That commit may have updated only one part, so still do steps 2 and 3 in full.
2. Check every guide card against the code, not against memory:
   - Each control, gesture and button name it mentions exists, is spelled as on screen, and does what the card says in the view behind the card.
   - The control it is about is on screen behind the card and glows. A card that says "tap the heart" must show a heart.
   - Each icon in a card's `key` is the button's own icon, and none of that group's buttons is missing.
   - `TouchHint` acts out the gestures the first card names.
   - A new control that a first-time user would not work out alone is covered. Prefer a sentence on an existing card. Add a card only for something that fits none, and propose dropping or merging one if there would be more than six.
3. Check every sentence in About against its source:
   - Data sources, dates and licenses match the bundled files' headers, `tools/`, `docs/moon-data-sources.md` and `docs/non-stellar-objects.md`. Keep license and acknowledgment wording exactly as the source requires; never shorten or drop it.
   - "What is real" and "What is not" match what `Renderer.swift` and `OrreryKit` draw now, including every option in `Preferences.swift` that changes what is drawn.
   - Do not guess a fact. If no source in the repo settles it, leave the sentence and report it.
4. Edit only what is wrong or missing. Write for someone who has never seen the app: short, plain and friendly, no jargon, at most three lines of a card on a phone. Update `README.md` where it says the same thing. If the number or order of cards changes, also update the `-guide` range in `README.md` and `OtherSunsApp.swift`, and the guide tests in `OtherSunsUITests.swift`.
5. Check it in the Simulator. Open each changed card with `-forget -guide N` and About with `-forget -sheet about`, and look at a screenshot: nothing cut off, and the right thing glowing. Run the UI tests with "Guide" or "FirstLaunch" in their names, including `testTheFirstLaunchFitsASidewaysPhone`. If the Simulator is unavailable, say what was not checked.
6. Report what was out of date and what changed, what was checked and already right, and anything left for the user to decide. If a screen changed, say that `refresh-style-guide` is due. Commit or publish only when asked.
