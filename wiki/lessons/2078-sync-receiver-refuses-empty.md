# Lesson: a receiver that replaces an alert list must refuse an empty list, or a bad send silences the alert (#2078)
Topics: security deploy-and-services

The VPS copy of `push-subs.json` (decision 0171) is replaced whole by `deadman-subs-record`. An empty list is valid JSON, but it would turn the deadman's push off without any error: a bug on the main host, or a stolen sync key, would quietly silence the one alert meant for the bad day. So the receiver refuses `[]` (exit 2, old file kept) and the sender keeps no "sent" mark, so it retries and shows the refusal in its log. A mutation that accepts `[]` is caught by `tests/deadman/test_subs_copy.py`.

Rule: when a write can only remove alerting, make the safe side the default: refuse it, keep the old state, and make the refusal loud.
