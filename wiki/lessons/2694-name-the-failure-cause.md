# Lesson: a fallback that swallows every failure must still print one line naming the cause, or a timeout, a budget cap and a crash look the same (#2694)
Topics: testing shell-and-scripts

draft-shadow-reply returned exit 1 with no word for every failure, so the shadow tick could not tell a timeout from a claude error. Fix: one short stderr line per cause (never the payload text), and the caller logs the last stderr line with the item key. Test each cause, and mutate the print away to prove a test notices.
