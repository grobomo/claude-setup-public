# Lesson: test a time window with fixed clock values, not two fast HTTP calls (#891)

BT8 checked the 200 ms input rate limit with two curl calls in a row and expected the second to get 429. On a busy CI runner the two curl starts were more than 200 ms apart, so the second got 200 and the check failed on a PR that did not touch the app. A test that needs the machine to be fast is a flaky test: a slower machine changes the answer.

Fix: the rate-limit function already took a `now` argument (BT9 used it). BT8 now calls it in-process with fixed times (t, t+0.5, t+3.1 under a 3 s gap), so the result does not depend on how fast anything runs. The gap became a setting (`COMMS_INPUT_GAP`) so the test can pick a wide window; a bad value stops the app at start instead of silently turning the limit off.

Reusable rule: give time-based code a `now` parameter (or a clock you can set) and test it with chosen timestamps. Keep the real-clock HTTP path covered by a check that does not race (here BT3 shows the handler passes codes through).

Check: `grep -n "now=" modules/comms-app/tests/test_serve_comms_app.sh` shows BT8 and BT9 using fixed clock values; no BT check expects two real requests to land within a time window.
