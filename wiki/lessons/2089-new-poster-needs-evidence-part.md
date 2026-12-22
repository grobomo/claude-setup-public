# Lesson: every tool that posts prose through `secretary say` must add its own Evidence: part (#2089)
Topics: board-and-github workers
<!-- Index: Lesson: a poster adds its own Evidence part (#2089) -->

The daily reflection comment for 2026-12-22 was refused by the evidence gate (#1607): it cites fact files by bare name and has no `Evidence:` part. #1901 fixed four posters, not this one, because the posters list (tests/claim-gate-posters.txt) says "via-secretary" and nothing checks that the text such a poster sends can pass.

Rule: a poster that sends model or data text keeps what it cites (copy into the kept-output dir, like tools/keep-output) and appends `Evidence:` with the absolute paths. Test it with a fake secretary that calls `claim_gate.check` on the real file; set `CLAIM_GATE_HOOK=/nonexistent` so the test makes no model call.

Still open: the weekly signals line (run-weekly-report.py) and the raw-gh security digest were not checked here.

Check: `sh modules/claude/daily-reflection/tests/test_post_daily_reflection.sh`.
