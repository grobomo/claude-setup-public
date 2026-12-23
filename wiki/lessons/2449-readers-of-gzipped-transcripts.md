# Lesson: before gzipping a file type, list every reader and check it takes both forms (#2449)
Topics: workers

Readers of ~/.claude/projects/*.jsonl: write-session-state.py, report-claude-usage.py, session_restore.py, compare-claude-runs, report-subagent-models.py take .jsonl.gz. write-task-line-from-transcript.py, outcome.py, count-transcript-friction and silent-watch read only .jsonl, but only files changed recently (the cleaner gzips after 2 days idle), so they never meet a .gz. Check with `git grep -l projects | xargs grep -L gzip`.
