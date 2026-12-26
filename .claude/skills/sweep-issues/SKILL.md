---
name: sweep-issues
description: Sweep Other Suns' open GitHub issues, close work completed by merged PRs, and consolidate duplicate ideas while preserving distinct follow-ups. Accepts an optional label, milestone, or topic.
---

# Sweep open GitHub issues

Use the connected GitHub tools or `gh` against `jordotech/other-suns`. Walk all pages of open issues in the requested scope. Read issue bodies, relevant comments, linked PRs, and project or dependency context when it affects what remains. Search beyond the filter to find an existing canonical issue.

## Close completed work

- Identify the resolving PR through GitHub links, closing references, or matching issue and PR scope. Verify the PR is merged, has a merge timestamp, and targeted `main` or the issue's intended branch. Read the PR and check that it satisfies the issue's full scope. A mention, partial fix, or similar title is insufficient.
- Check for outstanding acceptance criteria, rollout, or verification explicitly tracked by the issue. For partial work, keep the issue open and surface the remaining work and merged PR. Close fully delivered issues as `completed` and cite the resolving PR in the closing comment.

## Consolidate ideas

- Compare intended outcomes and acceptance criteria. Pick an open issue as canonical based on which has the clearest scope, useful discussion, or active work. Preserve unique requirements, examples, and links from duplicates in the canonical issue before closing anything. Keep the original issues and discussion available through reciprocal links and avoid copying sensitive material.
- Close a redundant issue as a duplicate of the canonical issue, for example `gh issue close 123 --duplicate-of 456 --repo jordotech/other-suns`. Keep separate deliverables open. When appropriate, propose linking them as related issues or subtasks. If consolidation would change scope or priority, report the recommendation for the user to decide.

## Apply and report

Invoking the skill authorizes verified completions and clear duplicate consolidation. An audit, preview, or request for recommendations is read-only. Recheck each affected issue and resolving PR immediately before writing. Verify the closure reason and canonical link or resolving PR afterward. Leave Git branches, worktrees, and project settings alone.

Report the scope and number of issues scanned, links to completed issues and their PRs, duplicate-to-canonical mappings and what was carried over, and decisions still open. Say where coverage stopped if pagination or access prevented a full sweep.
