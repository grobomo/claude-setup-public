# Lesson: a PR held on purpose must be a draft, or the age limit counts it as stalled (#2663)
Topics: workers board-and-github

PR 2278 (a fold that had to wait for a 1-minute job lane) was held by review at 03:22 and stayed a normal open PR; with the later CI fix rounds it reached 8.2 h and the scorecard (#325) and OLD PR alarm flagged it. The wait was real but intended. A draft is the one state both the merge sweep and now the scorecard/alarm read as "not waiting on us".

Check: `tests/test_worker_alarm_oldpr.sh` O5 and `test_score_manager.sh` "a draft ... not counted".
