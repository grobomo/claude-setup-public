# Lesson: a test that counts "per-PR gh calls" by exclusion breaks when a once-per-sweep call is added (#3731)
Topics: testing

<!-- Index: Lesson 3731: count-by-exclusion fakes go stale || merge sweep slot-skip test -->

tests/test_merge_sweep_slot_skip.sh counted every gh call except a short list of once-per-sweep ones. #2541 added one once-per-sweep call (the labels=blocked api read); the count rose and the test failed, though the sweep was right. Fix: add the new call to the exclusion. Rule: when a sweep gains a once-per-sweep gh call, grep the tests for a call counter and update it in the same PR.
