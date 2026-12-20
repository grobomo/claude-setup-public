# Lesson: a reaper that only looks at parents misses a live run whose card left Now (#1669)
Topics: testing shell-and-scripts

The orphan reaper (#810) only found processes that lost their parent, so a healthy-looking route whose card was no longer in Now ran on. The check is: leader's route-N not in the board's Now set. Two traps: an empty or failed board read must stop nothing (fail open), and the grace period must cover the lag of Now behind the task lines. A test that fakes the board and route-stop by env var proved both, and a mutation of each guard was caught.
