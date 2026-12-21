# Lesson: a scenario's expected answer must be written by hand, not read from the thing it tests (#1911)
Topics: testing
<!-- Index: Lesson: scenario expectations by hand (#1911) || generated pain scenarios -->

The 32 pain scenarios are generated, but their expected owner and runbook come from `tests/pain/rca-signals.json`, typed by hand, never from `modules/pain/catalog.json`. If the expectation were read from the catalog, a wrong owner would change both sides and every scenario would stay green. Prove it with a mutation: change one catalog owner in a temp copy (`PAIN_MODULE_DIR`) and check exactly the scenarios of that kind go red.

Gotcha: a kind is shared by several RCAs (`state_mismatch` has 6), so a wrong owner on a shared kind fails all of them. The test mutates a kind that only one RCA uses.
