# Lesson: check a registry and its files in both directions, or one side drifts silently (#2292)
Topics: testing

The pain catalog had a `sensor` field per kind and a directory of sensor scripts (#2261). Sensors were added for 11 kinds, but nobody set the field, so `verify.check` kept answering "waiting" for them: the scripts existed and never ran.

A one-way check (every named sensor exists) cannot see that. The pairing test (tests/pain/test_sensor_pairing.py) also walks the directory: every file must be named by a kind or sit in an allowlist with a reason. Then a new sensor without a catalog line is a red test, not a dead file.

Gotcha: turning a sensor on changes behaviour downstream. Tests that used the real catalog and expected "verifying" (no sensor) now see "diagnosing". Grep the tests that load the registry before you change it.
