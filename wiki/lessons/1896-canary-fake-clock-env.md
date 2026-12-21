# Lesson: a deadline tool takes its clock from an env var, so tests cover late and not-yet-due without sleeping (#1896)
Topics: testing

`tools/canary` reads `CANARY_NOW` (epoch) in place of the real time. The test sets it per case and serves comments with chosen `created_at` times from a fake gh, so on time, late, no reply and not yet due each run in milliseconds. A mutation that drops the deadline compare (`if times:`) is caught by the late-reply case.
