# Lesson: approval and send-back must share one source of truth (#2204)
Topics: workers board-and-github

PR 1873 merged a minute after the manager sent it back: the auto-review wrote the approval file (REVIEW_DIR/pr-N-HEAD12.ok) at 19:06:25, the send-back (last line `<!-- manager: changes -->`) was posted at 19:06:51, and nothing linked the two. The manual rule "rm the .ok before a send-back" lost the race.

Fix: the send-back path itself deletes pr-N-*.ok (tools/secretary, before queueing the post), and the merge gate (tools/self-merge-pr, gate_send_back) refuses when the newest "[L4 claude]" comment is a send-back newer than the .ok's mtime. Two sides, because an .ok can be written after the send-back by a review that began before it.

Check: when one fact lives in two places (a file and a comment), make the writer of either one update or check the other, in code, never as a hand step.
