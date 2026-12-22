# Lesson: the sensor coverage scan only sees a pain call whose --kind and --source are literals on the same line as PAIN_CMD (#1988)
Topics: testing shell-and-scripts

My first worker-alarm version picked kind and source from a table and passed them as variables. The tests passed, but `tests/pain/test_sensor_coverage.py` still listed rca 0021, 0027 and 0029 as UNCOVERED: it greps each line for `pain-raise|PAIN_CMD` plus a literal `--kind X` and `--source Y`.

Rule: in Python, write each event as one list line, `[PAIN_CMD, "--kind", "K", "--source", "rca.NNNN", ...]`; in shell, one call (backslash continuations are joined). Run the coverage report before you trust a green sensor test.
