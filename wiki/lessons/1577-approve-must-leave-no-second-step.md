# Lesson: when approval has two halves, one tool must do both (#1577)
Topics: workers security

approve-pr wrote the local .ok file but a protected PR also needs a "Manager: OK" PR review on the head (the merge guard reads only that). PRs 1331 and 1130 sat "approved but protected" until someone posted it by hand.

- Rule: if a gate needs two proofs, the approving tool produces both, and prints which it did ("review posted" / "not protected").
- Fail closed: if the protected check cannot be read, exit 6 and post nothing, so a protected PR is never silently left half approved.
- Reuse the checker (tools/check-protected-paths), not a copy of the list.
