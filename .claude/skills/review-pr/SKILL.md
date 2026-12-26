---
name: review-pr
description: Review an Other Suns GitHub pull request, post actionable findings inline, and request changes when the findings warrant it. Accepts a PR number or URL.
---

# Review a pull request

1. Resolve the supplied PR number (`103` or `#103`) or GitHub PR URL in `jordotech/other-suns`. Read the PR description, linked issue and acceptance criteria, and existing review threads. Ask for the PR if the input is missing or ambiguous. Report the status if the PR is already merged or closed.
2. Record the current head SHA and review its diff against the merge base with the PR's target branch. Read the applicable `CLAUDE.md` guidance and trace changed behavior through its callers and tests. Reproduce suspected defects with focused checks when practical. Run checks in an isolated checkout when they need a working tree. Pull requests have no CI checks, so run the tests near the change yourself. Muse has no Xcode: build its PRs and run their UI tests on this Mac. Leave the user's checkout and the PR branch alone.
3. Report only discrete, actionable defects introduced by the PR or unmet acceptance criteria. For each finding, explain the triggering scenario, impact, and expected behavior or suggested fix. Use the tightest relevant line in the current diff. Include an existing unresolved finding only in the review summary if it still applies. Avoid posting duplicate inline comments.
4. Recheck the head SHA before posting. If it moved, verify the findings and their anchors on the new head. Submit one GitHub review with the inline comments, tied to that SHA. Use **Request changes** for findings that should be addressed before merge. If GitHub disallows that review status, such as when the authenticated user owns the PR, post a **Comment** review with the same findings and say that changes are requested in the review body. If a finding cannot be anchored in the diff, include it in the review body. Use a **Comment** review with a short summary and any verification gaps if there are no actionable findings.
5. Verify that the review and comments appear on GitHub. Return the review link, review status, key findings, and checks run. If posting fails, report the blocker and give the draft findings in the conversation.

Invoking this command authorizes posting the review. A request for a private or draft review only authorizes reporting findings in the conversation.
