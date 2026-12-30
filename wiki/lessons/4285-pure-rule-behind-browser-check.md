# Lesson: put a browser check's rule in a pure module so a unit test with fake boxes proves it where no browser runs (#4285)
Topics: testing

A size check like "every header button is 44x44" lives in two parts: the browser step that measures (`take-screenshots.py`, CI only, needs Chrome) and the rule that judges the numbers (`modules/comms-app/tests/lib/tap44.py`, plain Python). The rule gets a unit test with fake boxes (`test_header_buttons_tap44.py`), so `tools/run-local-tests` and a mutation (44 -> 40) prove it on a host without a browser. A static CSS grep alone cannot show the real box size.
