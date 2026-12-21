# Lesson: a shadow compare must treat a crashed safety check as a refusal (#1805)
Topics: testing workers

The replies shadow asks tools/check-claims about each draft. If the check crashes, counting the draft as passed would turn a broken gate into `match` rows and hide `unsafe` drafts. The rule: any non-zero exit (refusal or crash) is "refused". A unit test of the exit-code mapping and the scenario both catch the mutation `return False`; the first unit tests alone did not (run-mutation showed it), so the mapping got its own test.

Check: `tools/run-mutation modules/phase5/replies_shadow.py 'return r.returncode != 0' 'return False' -- python3 -I tests/phase5/test_replies_shadow.py` prints CAUGHT.
