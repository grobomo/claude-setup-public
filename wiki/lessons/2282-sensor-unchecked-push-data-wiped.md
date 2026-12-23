# Lesson: a test that writes its fixture once per call must delete it before checking "input missing", or the old file makes the check pass for the wrong reason (#2282)
Topics: testing

The data_wiped bad-input test called the sensor with no baseline after an earlier call had already written one; the sensor read the stale file and exited 0. The fix was in the test (remove the file first), not the sensor. Rule: in a "missing input" case, remove the input explicitly, then assert. Also: a "zero against a baseline" sensor needs a test where the baseline itself is empty (healthy), or a mutation that drops the baseline survives.
