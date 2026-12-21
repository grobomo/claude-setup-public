# Lesson: in a no-NULL contract, "null until X exists" means an optional field left out, not a new nullable type (#1820)
Topics: testing general

The card asked for a status field "sync lag (null until sync exists)". The hub contract has no null type: its validators (`tests/hub/test_contract.py`, the stub's `check`) know only string, integer, boolean, object and array, and the real hub strips NULL columns (`clean()` in `modules/hub/routes.py`). Adding a nullable type would have touched three validators and the schema test.

The simpler, consistent design: make the field optional and omit it while it has no value; the test asserts it is absent. Same for nested counts: the validators only follow `$ref` inside arrays, so flat integer fields (`tasks_ready`, `slots_busy`) are checked strictly where a nested object would not be.

Rule: before extending a schema, read what its validators can check, and shape new fields to fit that.
