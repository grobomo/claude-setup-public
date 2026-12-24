# Lesson: an ender that only looks inside the creator's window misses every deadline made before the ender shipped (#2721)
Topics: testing workers
<!-- Index: Ender needs its own scan, not the creator's window (#2721) || read pending deadlines, not recent items -->

The shadow tick ended reply deadlines only for items under WINDOW (24 h). Deadlines made before the #2683 fix shipped, for items now older than that, stayed pending and each raised a deadline-late message.

**Lesson:** when a fix ends things a job created earlier, scan the things themselves (GET /deadlines, pending) and look up their owner, not the job's own recent-work list. Cap the work per tick (50) so a backlog drains over a few ticks. Leave alone what you cannot prove handled (open or unknown item).
