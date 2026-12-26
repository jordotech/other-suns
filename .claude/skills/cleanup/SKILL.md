---
name: cleanup
description: Verify that the pull request resolving an Other Suns GitHub issue was merged, close the issue, update local main, and clean up its local Git worktree, topic branch, and leftover Xcode build files. Accepts an optional issue number or URL.
---

# Clean up a ticket

## Verify the merge

1. Resolve the supplied issue number (`102` or `#102`) or GitHub issue URL in `jordotech/other-suns`. With no argument, use the most recent unambiguous ticket from this session. Ask for the issue if the context is missing or more than one ticket fits.
2. Find the PR that resolves the issue using GitHub's linked PRs, closing references, or the PR identified in the session. Verify that it covers the ticket's scope. A PR that only mentions the issue or delivers a partial fix is insufficient. If the resolving PR cannot be identified confidently, stop before closing or deleting anything.
3. Read the PR's current GitHub status and verify `MERGED`, a merge timestamp, and the intended base branch (`main` unless the ticket specifies another target). Record the PR URL, head branch, and head commit for local cleanup. A closed PR or passing checks alone do not establish a merge. If the PR has not merged, report its status and stop.

## Close the issue

If the issue is open, close it as completed using GitHub or `gh issue close <number> --repo jordotech/other-suns --reason completed`. Verify its closed state. If GitHub already closed it, continue with local cleanup. If closing or verification fails, report the blocker and leave the local work in place.

## Clean up local Git state

- On a local machine, use `git worktree list --porcelain` to locate the `main` checkout and the dedicated worktree and topic branch associated with the merged PR. Work from a different checkout when removing a linked worktree. Preserve the primary checkout, protected branches, other tickets' worktrees, and remote branches. In a hosted cloud environment, leave the managed checkout alone.
- Bring local `main` up to date even when the topic worktree and branch are already absent. Run `git pull --ff-only --no-autostash origin main` in the worktree that has `main` checked out. If no worktree has `main` checked out, use `git fetch origin main:main`. Verify that local `main` matches `origin/main`. If Git cannot fast-forward safely, report why and keep local changes intact.
- Before removing a worktree or branch, verify there are no uncommitted changes, untracked work, or local commits outside the merged PR. Only clean up a tip that is already reachable from the fetched target branch or exactly matches the verified merged PR head. If anything is dirty, locked, divergent, or ambiguous, leave it in place and report why.
- Use `git worktree remove <path>` without force, then delete the matching local topic branch if it is no longer checked out. Prefer `git branch -d <branch>`. A squash or rebase merge can leave the PR head outside the target branch's history. If `-d` refuses for that reason, use `git branch -D <branch>` only after verifying the local tip exactly equals the merged PR head and the branch is unchecked out everywhere. Recheck the remaining worktrees and branches.

## Delete leftover build files

Each worktree leaves about 4 GB of Xcode and Simulator build files in `~/Library/Developer/Xcode/DerivedData`, which `git worktree remove` does not touch. After the Git cleanup, on a local Mac, and even when the worktree was already gone:

1. From an up-to-date `main` checkout, run `python3 scripts/clean-build-files.py` to list what it would delete: DerivedData whose checkout no longer exists, and DerivedData of linked worktrees unused for 3 days. These are caches that the next build makes again.
2. Check that every listed path belongs to this project's worktrees, then run it again with `--delete`. Invoking this skill authorizes that. If something looks wrong, leave it all in place and report it.
3. Leave the primary checkout's `build/`, archives, IPAs, other projects' files, and the simulators alone. Other sessions share the simulators, so never erase or delete one here.

## Report

Report the merged PR, the issue's closed state, the local `main` update, and which local items were removed, already absent, or retained. Give the disk space the build files freed.
