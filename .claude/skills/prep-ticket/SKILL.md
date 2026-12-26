---
name: prep-ticket
description: Enrich an existing Other Suns GitHub issue with a coding-assistant handoff. Resolve a linked issue from a PR or use the issue in context. Refresh the marked handoff in place on repeat runs.
---

# Prep a ticket

Use `prep-ticket [PR number or URL]`. An explicit issue URL or `issue #N` also works. Prepare the issue in `jordotech/other-suns` without implementing it.

## Identify the issue

- With no argument, use the issue clearly targeted in the session. If the context identifies only a PR, resolve it as below.
- For a PR, inspect GitHub's linked closing issues (`gh pr view N --json closingIssuesReferences,body,title` or the GitHub connector). If no closing issue is linked, check explicit issue references in the PR description and verify that the referenced issue tracks the same work. A dependency or incidental mention is insufficient. Confirm the target by reading the issue and its comments. PRs and issues share numbering, so resolve the supplied PR number through its links.
- If no target can be established, or multiple issues remain plausible, ask which existing issue to enrich. Preserve parent and sub-issue scope.

## Write the implementation handoff

Read the issue, relevant discussion, applicable repository guidance, and current code and tests. Check the base branch and any relevant PR diff before describing what already exists. Keep the author's requirements and decisions. Resolve routine implementation details from evidence and label uncertain or unresolved product choices.

Write for a junior developer opening the ticket in a fresh session. Include the following where they apply.

- **Outcome and reproduction.** Describe the user flow and gap, with expected behavior and a concrete example or safe fixture. Identify affected environments or entry points when known.
- **Where to start.** Link verified source files, symbols, tests, and related issues or PRs. Explain the current flow, which layer owns the change, and the first useful investigation or implementation step. Use GitHub links that work for a reader outside the local checkout.
- **Implementation boundaries.** Describe the proposed approach, important invariants, edge cases, compatibility, and out-of-scope work. Distinguish requirements from suggestions. Cover saved data, shared links, or the web version's parity with `OrreryKit` only when relevant. Keep credentials, private data, and raw logs out of the ticket.
- **Verification.** Give an observable acceptance checklist. Name the first failing regression test, where it belongs, relevant fixtures and commands, and what evidence to attach. Prefer an `OrreryKit` test, which runs in seconds, over a UI test when either can show the behavior.

## Update the issue description

Put the handoff in a single managed block. Use these exact boundary markers and a visible heading.

```markdown
<!-- prep-ticket:begin -->
## Coding assistant handoff

Prepared with `prep-ticket`.

[Handoff content goes here.]
<!-- prep-ticket:end -->
```

Append this block on the first run. If the description already has detailed handoff material outside the markers, reuse it and add only missing guidance. On later runs, treat the marker as evidence that the issue was prepared. Verify the existing handoff against current evidence and leave the issue unchanged if it is still accurate. If it needs a refresh, revise only that block and preserve valid details, including human edits. If markers are malformed or duplicated, inspect the body and resolve the ambiguity before writing.

Re-read the body before saving to preserve concurrent edits. Use the GitHub connector's issue update or `gh issue edit N --repo jordotech/other-suns --body-file PATH`. Verify the final body has one managed block and the existing description outside it is preserved. Report the issue link and what was added, refreshed, or already current.
