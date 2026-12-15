# Lesson: l1.log "at" is local time plus a TZ name, parse the first 19 chars (#501)

The l1.log field "at" looks like "2026-12-14 09:30:00 CET". `time.strptime` with `%Z` only knows the machine's own zone names and fails on others, and a naive parse of the whole string raises ValueError. The scorecard cuts to the first 19 characters and reads them with `time.mktime`, which treats them as local time, the same clock that wrote them. A bad line counts as "bad" and is skipped, never a crash.

Check: `bash modules/claude/daily-reflection/tests/test_score_manager.sh`, then change `[:19]` to `[:10]` in `l2_answers` and see it fail.

Gotcha: a mutant of the same file size (`[:19]` to `[:10]`) edited and restored within one second reuses a stale `.pyc` (Python checks mtime in seconds plus size), so the "clean" run still fails. Run mutants with `PYTHONDONTWRITEBYTECODE=1` or delete `__pycache__` first.
