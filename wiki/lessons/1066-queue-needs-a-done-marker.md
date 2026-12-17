# Lesson: a trigger that queues work must also move the marker that says "done" (#1066)

The UX walk threshold counted changes since LAST, but only closing the old card moved LAST. The walker run (#1057) never did, so one big change queued a run after every deploy. Fix: each queued entry carries the head commit; an ok run writes it to LAST. A skip or failure leaves LAST alone. Guard the old path too: a closing card must not move LAST back to an older commit.

Check: a mutation that drops the record call must fail a test; so must one that drops the no-move-back guard.
