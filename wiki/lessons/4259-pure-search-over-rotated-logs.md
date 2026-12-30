# Lesson: a log search must list rotated files too, and a test must hide a keyword there (#4259)
Topics: comms-app

- A reader that opens only the live file forgets everything older; glob the rotated names (`NAME.*`, escaped) and read them oldest first.
- Sort by the row's own time, not file order: rotated names are not guaranteed to sort by age.
- Proof: a mutation that skips rotated files fails the test (4 checks).
