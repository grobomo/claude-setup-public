# Lesson: a sha check done twice needs one mutation per layer (#1876)
Topics: testing

In scenario cutover-review the head-sha filter exists in the hub query and again in `newest_answer`. Dropping only the second was NOT CAUGHT, since the hub already filters; dropping the query filter was caught. `tools/run-mutation --file` shows each layer on its own line, so a layer that is only defense in depth is visible (it has its own unit test in tests/test_merge_hub_verdicts.sh).
