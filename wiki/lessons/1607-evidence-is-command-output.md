# Lesson: kept evidence must be command output, never text the command prints by itself (#1607)
Topics: workers testing

Story (2026-12-20 04:08 CST): a manager note on #1658 was refused by the claims gate. The kept file held `print("PR 1445 merged 02:37 CST")`: a sentence typed into the script, not data. The checker read it as my own claim and said "evidence says no". The same note also claimed "all 5 workers busy", but the newest tick rows read "error" (lock-held, #1679). The retry kept the real sources (`gh pr view --json mergedAt`, `git log %ci`, the routes.db splits rows, the tick rows, with TZ=America/Chicago and `date` on the first line) and claimed only what those lines show. It passed.

Check: every line in a kept file that backs a claim comes from a tool (gh, git, a database, a log), the file shows its timezone, and each claim in the note can be matched to a line in it word for word.
