# Lesson: a sensor test should compare its pain call with the shared signal catalog, not with literals copied into the test (#1974)
Topics: testing shell-and-scripts

A fake PAIN_CMD that logs its argv as JSON lets a Python check load tests/pain/rca-signals.json and recompute the fingerprint with modules/pain/fingerprint.py. A catalog edit or a sensor drift then turns the test red, where hard-coded strings in the test would drift silently with the sensor. Gotcha: the catalog nests entries under "rcas", so read the top-level shape first.
