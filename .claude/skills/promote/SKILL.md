---
name: promote
description: Promote an already-uploaded, recorded build to external TestFlight with `just promote`, or check eligibility first. Accepts check, or an explicit VERSION BUILD.
argument-hint: "[check | VERSION BUILD]"
disable-model-invocation: true
---

# Promote a recorded build to external testers

1. Always run `just promote check` (or `just promote VERSION BUILD check`) first and show the selected build and its review status.
2. Confirm the build came from `main`: a `chore: record TestFlight build N` commit names it. A build uploaded from another branch has no record. If you find none, say so and ask.
3. With the `check` argument, stop after step 1.
4. Otherwise **ask for an explicit yes naming the version and build**, then run `just promote` (the recorded build on `main`) or `just promote VERSION BUILD`.
5. Report what was submitted. The external group is `anyone`, the one with the public link. Availability still depends on Beta App Review; do not say testers have it until it does.
