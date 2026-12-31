# Lesson: tie each watch signal to a covering delegate key, or the alarm only repeats (#4497)
Topics: workers testing

A threshold alone only says "something is wrong". The check that matters is "is someone already on it": here an open delegate row naming `p0-support:SIGNAL`. Show the key, or "none" plus a rule break.

**Lesson:** a test that checks "not none" with a substring can match a cause name (`none-startable`); assert on the exact phrase ("none for").

**Lesson:** a hook test run by a worker under `claude -p` is skipped as headless; put a fake `claude` parent script in front of the hook (see test_correction_gate.sh).
