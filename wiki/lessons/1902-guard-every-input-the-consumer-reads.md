# Lesson: a guard must check every input the consumer reads, not just the one it was written for (#1902)
Topics: gsu approval-queue

gsu joins sudo-plan.md and every sudo-plans/*.md into one batch (claude-sudo-window.sh). The approval-queue "no stacked plans" guard looked only at sudo-plans/, so a stale sudo-plan.md from a test two days earlier joined the user's batch and gsu refused the whole run. When writing a guard, list the inputs from the consumer's code (here the `cat "$1"; for f in "$2"/*.md` line), not from memory. A cheap second net: an age warning in the session facts, so a left-over file is seen before it bites.
