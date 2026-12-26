---
name: wiki-update
description: Review and update the Other Suns GitHub wiki against the latest repository code and configuration. Accepts an optional page or topic to narrow the review.
---

# Update the project wiki

1. Read the repository’s `CLAUDE.md` and fetch `origin/main` in `jordotech/other-suns`. Use the fetched commit as the source of truth and record its SHA. If the user specifies another ref, verify and use that ref. Inspect it without switching or editing the user’s checkout. If fetching fails, report which revision you can verify.
2. Clone `https://github.com/jordotech/other-suns.wiki.git` into a separate temporary directory, or reuse a clean wiki checkout after a fast-forward update. The wiki's branch is `master`. Review all wiki pages by default. If the wiki holds only GitHub's placeholder `Home.md`, propose a short list of pages drawn from `README.md` and `docs/` and draft those. If a page or topic is supplied, include the related pages when they describe the same behavior.
3. Compare the wiki against the actual code, checked-in configuration, scripts, tests, and runbooks. Check diagrams as well as prose, especially controls and gestures, launch arguments, data sources and their licenses, the build and release commands, and what Sentry receives. Distinguish what is on `main` from what a TestFlight build or the live web version has. If a live claim cannot be verified, qualify it instead of guessing.
4. Fix verified discrepancies in the wiki checkout. Preserve page names, useful explanations, and existing links where possible. Check the edited links, diagram nodes and edges, and command examples. Use syntax checks for shell snippets and review `git diff --check`. Keep secret values out of the wiki, which is public. The refresh covers documentation only.
5. Report the reviewed repo SHA, changed wiki pages, and verification gaps. If everything matches, report that. Keep unpublished edits in the wiki checkout and provide its path. If the user asks to publish, commit and push to the wiki remote and verify its updated head.
