# Lesson: a protected-path hand merge needs the "Manager: OK on SHA" review before tools/hand-merge-pr (#1152)

tools/hand-merge-pr refuses until the PR has a review (not a comment) saying "Manager: OK on <full head sha>". Order: read the diff, post the review for that exact head, then run hand-merge-pr. A new push changes the sha and needs a new review. Related: tools/secretary takes its flags before `-F FILE`, and a reply on an issue with open ask buttons must repeat the ask marker.

Check: `gh pr view N --json reviews` shows the OK review on the current headRefOid before the merge.
