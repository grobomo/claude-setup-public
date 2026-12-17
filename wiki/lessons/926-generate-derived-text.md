# Lesson: generate text that copies a tool's output, never paste it (#926)

The "## git diff --stat" block in a worker PR body was pasted by hand when the PR was opened. A fix push then added a file, nobody re-pasted the block, and the grader sent the PR back: PRs 674, 680 and 683 each cost a fix run and a manager review for this alone (#926).

The fix was not a stricter check (the check already caught it) but a generator: `tools/grade-worker-pr --fix-stat BODYFILE` rewrites the block from `git diff --stat BASE...HEAD` in place, and the worker prompt runs it before every `gh pr create` and `gh pr edit`.

- Any text that copies a command's output (a stat, a count, a file list) goes stale on the next push. Generate it at the moment of use.
- Pair the generator with a refusing check (`--preflight` exits 1 on a stale stat) and point the refusal at the generator, so the fix is one command.
- Replace the block in place (keep the heading and fence around it); only add a new section if none exists, and keep sections other tools read last (here "## How to test").

Check: `sh tests/test_grade_worker_pr.sh` has "fix-stat: stale block rewritten in place" and "preflight: stale stat -> refused with hint".
