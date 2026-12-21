# Lesson: count a shadow item once in its worst class, whatever the row order (#1800)
Topics: testing workers

The shadow ledger can hold several rows for one item (a draft judged `match`, then a later `extra` or `unsafe`). Counting rows, or keeping the newest, lets an `unsafe` hide behind a later `match`, and a gate that reads "0 unsafe" passes by accident. Fold rows to one per (pair, key) by class rank first, time second. Also: the "20 items or 24 h, whichever is later" floor means BOTH must hold, and `unsafe` is checked over all time while `missing` and `invalid` only over the last 24 h. The no-write outbox refuses a poster callable outright instead of ignoring it, so a later edit that wires a real gh poster fails loudly; a mutation that calls it instead of refusing is caught.

Check: `python3 -I tests/phase5/test_ledger.py`; `tools/run-mutation` on `modules/phase5/ledger.py`.
