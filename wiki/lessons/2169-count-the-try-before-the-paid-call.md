# Lesson: write the try count before the paid call, not after (#2169)
Topics: phase5
**Lesson:** a counter written after the call is lost when the process is killed mid-call (systemd TimeoutStartSec), so the next run repeats the paid call forever. Write the count first. Also make per-call timeout x calls + margin fit under the unit timeout, and test that sum from the files.
