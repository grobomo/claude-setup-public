# Lesson: wrap each step of a loop, do not patch each bad input (#365)

RCA 0018 and 0020 each stopped all routing for one unexpected input, and each fix added a test for that one shape. The next shape would do the same. A per-step wrapper (catch, log the traceback, record the step name, carry on) fixes the whole class. Decide per step what "failed" means: the limits check fails closed (counts as high) and a failed assign starts nothing, so an error never starts more work.

Check: make each step raise in a test driver (monkeypatch) and assert the later steps still ran. Then mutate: remove the try/except and see those tests fail.
