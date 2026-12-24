# Other Suns

For iOS UI changes, open the [app style guide](docs/style-guide.html) in a browser and reuse `Theme` colors and existing SwiftUI patterns.

## Delegating to Muse

Muse is the coding agent that takes tickets for this repo. Hand off a ticket only when asked to.

- Send the task in Slack, channel #bots, addressed to @jimbo. Give the issue link, the base branch, what done looks like, and the tests to write first.
- Muse's Slack polling is unreliable, so every handoff and every follow-up also goes out as an email to **jimbo-jordan@muse.ai**. Summarize the task, link the issue and the Slack message, and repeat the rules below. Send both every time.
- Muse opens a **draft PR** from its own branch. It does not merge, deploy, upload to TestFlight, or close issues. Merging is Jordan's call.
- Muse has no Xcode, so its Swift changes have only been checked with the Linux toolchain on `OrreryKit`. Build and test any Muse PR on a Mac before merging.
