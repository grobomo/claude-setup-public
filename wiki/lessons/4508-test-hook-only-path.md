# Lesson: a test-only env hook that is the only source of a value leaves the production path untested (#4508)
Topics: testing

The P0-busy meter looked up card labels only when MEASURE_LABELS_CMD was set, and only the test set it, so live runs always printed p0 0%. Give the hook a real default (here the board's cards copy), print "?" rather than 0 when the value cannot be read, and test with the hook unset. Source: wiki/rca/0114-p0-busy-meter-reads-zero.md.
