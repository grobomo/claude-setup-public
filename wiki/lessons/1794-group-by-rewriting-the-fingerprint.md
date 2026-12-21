# Lesson: group signals by rewriting the fingerprint before the post, so the store's unique rule does the merging (#1794)
Topics: testing

Grouping many subjects into one case looked like it needed a new contract field and a "join" route. It needs neither: the hub already keeps one open case per fingerprint and adds the subject on a merge, so `storm.place()` only swaps the signal's fingerprint for the open case's (or for `storm|FAMILY`) and posts as usual. Race safety stays in the store, and the contract is unchanged.
A rule that depends on a field the catalog derives (owner from kind) cannot be mutation-tested unless a case can carry a different value: the test reassigns one case's owner by `POST /cases/{id}/state` and expects no join.
Check: `python3 -I tests/pain/test_flood.py`.
