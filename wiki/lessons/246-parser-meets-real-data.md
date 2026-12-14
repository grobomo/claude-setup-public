# Lesson: run a new parser on real data before merging (#246)

**Lesson:** a worker's report tool passed 9 tests built on fake files. On the real account, 1 of 118 subagent meta files was 263 NUL bytes (a crashed write), and that single file made the whole report fail with no tally. Fakes cover the format you imagined, not crash debris. Before merging a parser of tool-internal files, run it once on the real directory.

Fix pattern: tell apart "file unreadable" (skip, count, name the first one) from "readable but the fields changed" (stop loudly). The first is damage, the second is a format change.

Check: `od -c FILE | head` shows NULs; a test with one NUL-filled file next to a good one must still print the tally.

Side finding: the same run showed 4 `Plan` subagents on Opus. Pass `model: "sonnet"` when spawning Plan for reviews.
