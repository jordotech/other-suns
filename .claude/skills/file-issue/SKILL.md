---
name: file-issue
description: File an actionable GitHub issue for Other Suns from the current conversation and any additional instructions. Use when asked to capture a bug, feature, or follow-up as a ticket.
---

# File an issue

1. Identify the ticket from the user's latest request and the recent discussion in the current session. Treat any arguments as additional instructions that take precedence over inferred details. Without arguments, use the most recent clearly actionable topic. If multiple plausible topics remain or the relevant context is missing, ask which one to file.
2. Search `jordotech/other-suns` for overlapping issues. If one already covers the requested work, return its link. Link related issues when they track distinct work.

## Write the handoff

Write for a junior engineer or coding assistant opening the issue in a fresh session. Give them enough context to start, make the right change, and verify it using the ticket and its links. Read the relevant code, tests, or design docs before naming implementation details. Include the following where applicable:

- **Context and outcome.** Explain the user-facing problem, affected flow or screen, and desired behavior. For a bug, give numbered reproduction steps, observed versus expected results, and the build, environment, and input when known. Link accessible evidence and use synthetic fixtures for private examples. Keep secrets, personal data, and private diagnostic payloads out of the issue: this repository is public.
- **Where to start.** Point to verified paths, symbols, existing tests or fixtures, and the relevant call path or ownership boundary. Link related issues, PRs, designs, and prerequisites. Identify the first thing to inspect if the cause is unknown. Label hypotheses and open decisions explicitly.
- **Scope and constraints.** State what the ticket delivers and any relevant invariants, compatibility needs, dependencies, and work tracked elsewhere. Describe the expected behavior with a concrete example when it helps. Suggest an implementation direction when evidence supports one and leave routine implementation choices to the engineer.
- **Acceptance and verification.** Use a checklist with observable pass conditions. Cover the main path and meaningful failure or compatibility cases. For behavior changes, name the regression test to write first and where it belongs. Include the relevant commands and setup, such as `just test-package` for `OrreryKit`, one UI test with `xcodebuild … -only-testing:OtherSunsUITests/OtherSunsUITests/<test>` for the app, or `node --test Orrery/orbit.test.js` for the web version. Name the device and evidence for any check on screen.

Keep small tickets short. Before filing, check that a fresh reader can find the right code, reproduce or exercise the behavior, and tell when the work is done. State meaningful gaps plainly and avoid inventing facts, file paths, or requirements.

## File and report

When the user asks to file an issue or invokes this command, create it with the connected GitHub tools or `gh issue create --repo jordotech/other-suns --title <title> --body-file <file>`. Use existing labels when clearly applicable: `ios` for the native app, `web` for the web version. A request to draft or discuss an issue only authorizes a draft. Add the issue to a GitHub Project or assign it when requested.

Return the issue number, link, and a short summary. If filing fails, report the blocker and preserve the draft.
