---
name: delegate-muse
description: Delegate a coding issue or scoped task to Muse, verify receipt, and hand off the resulting draft PR for review. Use when the user explicitly asks to delegate work to Muse; accepts an issue URL or number plus optional instructions, or an unambiguous task from recent context.
---

# Delegate implementation to Muse

## Resolve the assignment

Use the supplied issue or recent unambiguous task. The repository is `jordotech/other-suns` unless a link says otherwise. Read the latest issue, comments, accepted design decisions, relevant code and research evidence. Separate agreed requirements from open questions. A request to discuss a task or file a ticket alone does not authorize sending it to Muse.

Check for an existing Muse assignment or draft PR for the same task before creating another. Continue in the existing Slack thread when there is one; otherwise start a new message. Never restart or replace another active task silently.

## Prepare the handoff

Include enough context for an engineer without this conversation:

- Repository and issue links, intended base branch, concrete problem and expected behavior.
- Accepted approach, important invariants, compatibility requirements, boundaries and explicit exclusions.
- Relevant source paths, dependencies, fixtures, findings and their limitations. Distinguish public links from local-only artifacts; Muse may be coding in the cloud without access to this Mac.
- Actionable acceptance criteria, regression scenarios, project-required tests and verification commands. Muse has no Xcode, so it can check only `OrreryKit` with the Linux toolchain. Require accurate reporting of tests that could not be run.
- A separate implementation branch from the latest intended base; use a worktree when local, or an isolated cloud checkout. Preserve unrelated changes.
- A **draft PR** linked to the issue, ready for the requesting assistant's review. Unless the user separately authorizes them, prohibit merging, deploying, TestFlight uploads and issue closure.

Send relevant task context, not raw chat transcripts, credentials, unrelated personal information or private logs. Do not promise access to local snapshots that were not provided. If essential artifacts are inaccessible, arrange a suitable handoff or report that dependency.

## Send the handoff

Follow "Delegating to Muse" in `CLAUDE.md`, which has the channel, the handle and the email address. Every handoff and every follow-up goes out both ways:

1. Post the task in Slack with the connected Slack tools. Read the channel first, so you do not send a task twice, and keep the link to the message.
2. Then send the email with the connected Gmail tools. Summarize the task, link the issue and the Slack message, and repeat the rules.

Send each once, then read the Slack thread and the sent email back to verify delivery. Check for Muse's acknowledgement or a clarifying question. If delivery is ambiguous, look before retrying. If one of the two cannot be sent, say which, and give the user the prepared text instead of claiming the delegation succeeded. Never report work as started without Muse's acknowledgement.

## Track the review handoff

Report what was delegated, with links to the issue and the Slack message, and the verified status.

When the PR is available and review is requested, verify its actual head/base, review the code against the issue with the `review-pr` skill, and build and test it on this Mac. Keep implementation, review, merge and deployment authorization distinct. Do not claim a future review is complete, silently create a recurring monitor, or imply a background monitor is running when none exists.
