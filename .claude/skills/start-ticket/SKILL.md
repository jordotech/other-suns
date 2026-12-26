---
name: start-ticket
description: Implement a GitHub issue for Other Suns and open its pull request. Accepts an issue number or URL and uses an isolated Git worktree on local machines.
---

# Start a ticket

## Identify the work

1. Resolve the supplied issue number (`102` or `#102`) or GitHub issue URL in `jordotech/other-suns`. Read the issue, relevant comments, and linked requirements. Ask for the issue if the input is missing or ambiguous. Do not silently treat a pull request URL or an issue from another repository as an Other Suns ticket.
2. Check for an open PR that already implements the issue. If one exists, return its link and status. Continue on that PR only if asked. Flag any prerequisite or unresolved decision that prevents a correct implementation.

## Set up the branch

- **Local machine:** Before editing project files, fetch `origin/main` and create a dedicated worktree with a topic branch such as `claude/issue-102-saturn-rings`. From the primary clone, a typical command is `git worktree add -b claude/issue-102-saturn-rings ../stars-issue-102 origin/main`. Keep it beside the primary checkout, not inside: `just testflight` and `just release` refuse a checkout with untracked files. Run `just generate` there before building, because the Xcode project is not checked in. Reuse an existing dedicated worktree only after confirming it belongs to this ticket and is available. Run edits, tests, and commits from the ticket worktree. Preserve the primary checkout, and leave the worktree available for testing unless the user requests cleanup.
- **Cloud coding environment:** Use the checkout and branch supplied by the host. If the checkout needs a topic branch, create one there. Do not create a nested worktree.

## Implement and open the PR

1. Read the applicable `CLAUDE.md` instructions and find the code and tests for the ticket. For behavior changes, write the failing test first. Implement the smallest change that satisfies the issue. Run `just test-package` for `OrreryKit`, only the UI tests near the change rather than the whole 20 minute suite, and `node --test Orrery/orbit.test.js` for the web version. Pull requests have no CI checks, so these local runs are the only ones. Capture any checks you could not run and why.
2. Review the diff for unrelated changes and secrets. Commit with a subject testers can understand: `feat:`, `fix:` and `perf:` subjects become TestFlight's **What to Test** notes and set the version bump, so use `chore:` or `docs:` for anything they cannot see. Push the topic branch, or use the cloud host's branch publishing workflow, then open a PR against `main` using the available GitHub tools or `gh pr create`. Include `Closes #<issue-number>` when the PR fully resolves the issue. For partial work requested by the user, use `Refs #<issue-number>`. Summarize changes and verification, and include screenshots for visible UI changes when available. Use draft status when requested or when meaningful work is ready to share but required verification remains blocked.
3. Verify the PR exists with the intended branch and issue link. Return the PR URL, checks run, any blockers, and the local worktree path when applicable. If publishing fails, report the exact blocker and retain the branch and work.
