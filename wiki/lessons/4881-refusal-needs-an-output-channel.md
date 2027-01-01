# Lesson: a refusal that only prints is invisible: post it where the author and the router look (#4881)
Topics: workers board-and-github

tools/review-self-change-pr refused PRs with exit 1 and a printed line, but nothing read that line, so the author never saw it and no fix run started (RCA 0206). Every refuse path of an unattended tool needs an output channel: here a PR comment ending in the send-back marker that tools/route-prs already turns into a fix run. Tag it with the head sha so a sweep that runs every few minutes posts once per head, not once per run.

Check: tests/test_review_self_change_pr.sh "same head: not posted again".
