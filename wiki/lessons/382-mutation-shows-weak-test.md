# Lesson: a mutation that survives means the test was too easy (#382)

The P0 router test "idle worker does not get a normal card" passed even when the filter was replaced by `return True`. Why: the only other Queued card had just been freed in the same tick, and freed cards are skipped anyway, so nothing could ever be wrongly handed out. The mutation run exposed it; adding a fresh Queued card (7) to the scenario made the test fail on the mutant.

Also: a mutant can be equivalent (dropping `card == P0` from the stop filter changed nothing, because the label check covered the same case). That was dead code, so it was removed instead of tested.

Check: for each new rule, change it on purpose and see a named test fail. A mutant that passes means fix the test (or delete the redundant code).
