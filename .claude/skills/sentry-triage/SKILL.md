---
name: sentry-triage
description: Investigate recent errors in Other Suns' iOS Sentry project and propose actionable GitHub issues. Accepts an optional time window, environment, or focus.
---

# Triage Sentry errors

1. Sweep the [Other Suns project](https://jordotech-inc.sentry.io/issues/?project=4512654111014912&statsPeriod=14d): `other-suns-ios`, ID `4512654111014912`, in the `jordotech-inc` organization, configured in `OtherSuns/OtherSunsApp.swift`. There is no backend, and the web version does not report to Sentry. Default to the last 14 days across environments. Put `production` first, and label `development`, which is debug builds and the Simulator. Apply any requested window or focus and report the actual coverage.
2. Use available Sentry tools or the `sentry` CLI, such as `sentry issue list jordotech-inc/other-suns-ios --period 14d` and `sentry issue view <ID>`. Read recent error groups, including recurring and resurfaced errors. Follow pagination within the requested window or report where coverage stopped. For likely actionable groups, inspect representative events, the release and build, environment, device, exception and relevant frames. The app sends no breadcrumbs. If frames are unreadable, that build's dSYM upload may have failed: say so. Separate event counts from affected users and use counts for the requested window when available.
3. Trace each candidate to the relevant code, tests, or release. Distinguish confirmed behavior from hypotheses and note the next diagnostic when the root cause is unknown. Search `jordotech/other-suns` for existing issues and PRs, and link an existing ticket when it covers the same defect.
4. Report the window and the highest-impact findings first. For each new ticket proposal, include a title, user impact, sanitized Sentry links and release or environment evidence, reproduction or the next diagnostic step, likely code entry points, and concrete acceptance checks. Mention meaningful regressions already tracked and expected noise. Keep credentials, raw payloads, and personal data out of the report.

This is a read-only sweep. Present proposals in the conversation. Create or update GitHub issues or change Sentry state only when separately requested.
