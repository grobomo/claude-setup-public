# Lesson: a test that only reads real data needs a self-check with a known-bad row, or a dropped check passes silently (#2705)
Topics: testing

The first version of tests/test_retired_units_cover_inventory.sh ran only against the real timers.tsv, where every name is covered. A mutation that removed the existence check still passed (NOT CAUGHT). Feeding the check a fake retire row with no file and requiring a FAIL line makes the mutation fail the test.
