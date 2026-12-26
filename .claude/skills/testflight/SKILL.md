---
name: testflight
description: Upload the current branch to internal TestFlight from this Mac with `just testflight`, keeping the configured version.
disable-model-invocation: true
---

# Branch build to internal TestFlight

For testing a branch before merging. It keeps the configured version. On a branch other than `main` it records nothing.

1. Check the branch has no uncommitted or untracked files and is pushed with an upstream (`git status`, `git rev-parse @{u}`). The recipe refuses otherwise. A push is an outward action: if the branch is not pushed, say so and ask before pushing it.
2. On `main`, the recipe also pushes a build record to `main`. State that and ask for an explicit yes first, and mention `just release` if there are new `feat:`, `fix:` or `perf:` commits, since only that bumps the version.
3. Run `just testflight` in the background (it archives, exports, uploads, and waits for Apple to process the build, which takes several minutes), logging to the scratchpad. It needs `APP_STORE_CONNECT_API_KEY` and `ISSUER_ID` from `.env`, which a new worktree does not have.
4. When it finishes, report the version and build number from its "Shipping" line, and whether the upload, the test notes, and the dSYM upload to Sentry each succeeded. A failed dSYM upload does not stop the release, so look for it in the log.
