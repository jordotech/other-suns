---
name: release
description: From clean main, bump the version, upload to internal TestFlight, and record the build with `just release`. Pass external to also promote it to external testers (`just release-external`).
argument-hint: "[external]"
disable-model-invocation: true
---

# Release from main

1. Verify you are on `main`, clean, and up to date with `origin/main`. The recipe refuses otherwise.
2. The recipe pushes a release record to `main`. State that, list the `feat:`, `fix:` and `perf:` commits since the last `chore: record TestFlight build N`, and ask for an explicit yes before running.
3. Plain `release` runs `just release` (internal only). With the `external` argument, also **ask for a separate explicit yes**, then run `just release-external`: it promotes that exact build to external testers, the group with the public link, after Apple processes it.
4. Run it in the background and log to the scratchpad; it takes several minutes. It needs `APP_STORE_CONNECT_API_KEY` and `ISSUER_ID` in `.env`.
5. If it fails after the upload, do not run it again: the build is already with Apple. Follow `docs/release-checklist.md` to reconcile the version and build first.
6. Report the version and build number, the release record commit, whether the dSYM upload to Sentry succeeded, and whether external promotion was submitted or is waiting on Apple. Do not claim external availability: it depends on Beta App Review.
