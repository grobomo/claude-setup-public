# Lesson: before fixing a suspected bug, write the failing test first; it may already pass (#1344)

A body-only PR edit does not cancel a manager send-back in body_answers() (#699): it compares the newest ask time (ask_at) with the review's post time, so a send-back newer than the review (by more than 60 s) stays a fix run. Tests B4, B7, B8 show it; the mutation widening the 60 s window fails them. Source: #1340, #1344.

Gotcha: the router's own "changes" review comment also counts as an ask, so ask_at equals the post time; that is why the 60 s slack exists (B9). What could still cancel a send-back: an approval file (.ok, #879), a new commit, or a fix-run cap.

Topics: board-and-github
