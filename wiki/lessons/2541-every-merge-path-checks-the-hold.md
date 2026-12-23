# Lesson: every merge path must check a hold on the card, not only the sweep (#2541)
Topics: workers board-and-github

A card labelled `blocked` was a hold only the merge sweep looked at; `tools/self-merge-pr` and `tools/hand-merge-pr` merged its PR anyway when run by hand (part of #1728). A hold that one caller checks is a suggestion, not a hold.

Rule: put the check in the last step before `gh pr merge`, in every tool that calls it, and fail closed (labels unreadable = not merged). A caller higher up (the sweep) may skip early to save a slot, but may fail open, because the tools below it still refuse. Read labels over REST (`gh api repos/R/issues/N/labels`), not `gh issue view`: GraphQL budget (#1374).

Check: `bash tests/test_merge_refuses_blocked_card.sh`; a `tools/run-mutation` that turns the `if held:` off in either tool makes its test fail.
