# Lesson: a tool run at every session start must cap the gh block sleep, not wait it out (#1633)
Topics: board-and-github shell-and-scripts
<!-- Index: Lesson 1633: cap the gh block sleep in interactive tools || tools/doing blocked 10+ min -->

gh_limit sleeps out a block up to GH_LIMIT_MAX_SLEEP (120 s) per call, and a
sync-now makes many calls, so tools/doing hung 10+ min on every card switch.
Rule: a tool the manager waits on sets GH_LIMIT_MAX_SLEEP=0 (a blocked call
returns rc 75 at once) and wraps the slow child in `timeout`; the board timer
catches up later. Test it with a block mark 60 s ahead: without the cap the
test takes 60 s, with it under 5 s.
