# Lesson: when a test fires two detached jobs and checks their order, poll after EACH one, not once after both (#1548)
Topics: testing

SO3 posted stop-one and resume-one, slept 0.5 s, then checked the log held both lines in order. The server starts the tool with a detached Popen, so under two parallel suites a line can be late, and the two jobs can finish in either order. One poll after both requests (as SA2 had, #790) fixes "late" but not "swapped". Fix: wait for line 1 before sending the second request, then wait for line 2. Each poll is capped (100 x 0.1 s), so a real bug still fails. It was not a shared resource: each run already has its own mktemp state dir.
