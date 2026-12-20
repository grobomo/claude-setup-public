# Lesson: a schedule that files cards needs a per-slot memory, not a "was it filed lately" check (#1678)
Topics: workers testing

A reminder timer that only asks "is the card open?" files a card again right after each close, and one that files per missed slot buries the manager after a reboot. The tool keeps the last due time it handled per reminder: only the latest due time counts, and a slot skipped because the old card was open stays skipped.

Check: tests/test_manager_reminders.sh (fixture clock): missed slots file one card, an open card files none, the next slot after a close files again. Mutations removing either rule fail 2 and 3 checks.
