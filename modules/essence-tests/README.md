# essence-tests

Does a second Claude work like the first one? Run the same task on
both, then compare the transcripts: tools used, files read, sources
looked up, and method (read before change, test after, break test,
cite sources, ASCII, phone width).

Plan: [essence-transfer-tests](../../wiki/plans/essence-transfer-tests.md)

## Files
- `compare-claude-runs`: scores runs against a baseline run.
- `tests/`: offline tests (fake transcripts), one script per tool, run as `bash tests/NAME.sh`: `tests/test_compare_claude_runs.sh`, `tests/test_check_task_result.sh`, `tests/test_make_essence_bundle.sh`, `tests/test_pack_essence_runs_for_local_user.sh`, `tests/test_run_task_on_remote_claude.sh`.
- `tasks/`: the five tasks (prompt and checks each): `tasks/task-1-lookup-cite.md`, `tasks/task-2-vet-software.md`, `tasks/task-3-fix-and-prove.md`, `tasks/task-4-reply-on-issue.md`, `tasks/task-5-decide-and-record.md`. See `tasks/README.md`.
- `prepare-task-3-scratch.sh`: `prepare-task-3-scratch.sh DIR` copies agent-firewall to DIR and plants the task-3 bug.
- `check-task-result`: `check-task-result TASK.md RUN.jsonl` gives pass/fail per check in `tasks/task-N-*.md` (kinds: answer, command, read, wrote, method).
- `make-essence-bundle.sh`: `make-essence-bundle.sh OUT_DIR` copies the essence (global CLAUDE.md, settings, skills, project memory, private wiki) for a second Claude; a secret scan deletes it on any hit (exit 1). Never copies transcripts, ~/.ssh, gh auth or the ME results.
- `run-task-on-remote-claude.sh`: `run-task-on-remote-claude.sh HOST TASK.md bare|essence OUT.jsonl` runs a task with a second Claude on HOST over ssh, in a throwaway HOME (repo copy without this module; plus the bundle in essence mode, hooks cut down to PreToolUse); fetches the trace; removes the run folder. Denies `git push`, `gh`, `sudo`, `dnf install`. HOST needs python3, timeout, cksum and a logged-in claude.
- `remote-run-claude-task.sh`: the helper that runs on HOST for `run-task-on-remote-claude.sh`.
- `pack-essence-runs-for-local-user.sh`: `pack-essence-runs-for-local-user.sh OUT.tar.xz [TASK.md...]` packs the same BARE and ESSENCE run dirs for a second user on THIS server (#107) instead of ssh: one xz tar with the runs, the helper and `drive-essence-runs.sh SHARED` (runs them one at a time, copies traces and `progress.log` to SHARED, drops each run dir). Prints its sha256 so a gsu step can pin it. No secret: exit 1. Over `MAX_BYTES` (default 10 MB, the gsu-file limit): exit 1.

## First steps

Offline tests first (no second Claude needed):

```
cd modules/essence-tests
bash tests/test_compare_claude_runs.sh
bash tests/test_check_task_result.sh
./compare-claude-runs b.jsonl r.jsonl
```

## First-time use
1. Baseline: your own run, cut out of the session transcript
   (`~/.claude/projects/<project>/<session>.jsonl`) by two standalone
   shell calls and `--task NAME`:
   `: essence-mark NAME start`, do the task, then put the answer in
   the end marker as a heredoc:
   `: essence-mark NAME end <<'ANSWER'` ... `ANSWER`.
   Gotcha: the session transcript does not keep text written before a
   tool call, but it keeps tool inputs exactly.
2. Other run: `claude -p "TASK" --output-format stream-json --verbose
   > run.jsonl` (every tool call and result, one JSON per line).
3. `./compare-claude-runs base.jsonl run.jsonl` (add `--json` for all
   details).

Needs only Python 3 (stdlib).

## Limits
Method checks are heuristics (see the script header): a "test" is a
shell command naming tests/, test_, pytest, check- or make test. They
show habits, not correctness; check results per task as well.

## Tests
`bash tests/test_compare_claude_runs.sh` (26 checks; a break test that
switched off break detection was caught: 18/19).
`bash tests/test_make_essence_bundle.sh` (17 checks; with the secret
scan switched off, 3 fail: the break is caught).
`bash tests/test_run_task_on_remote_claude.sh` (44 checks, fake ssh
and claude; breaks caught: hooks kept, checks copied, no login
copy-back).
`bash tests/test_pack_essence_runs_for_local_user.sh` (11 checks,
fake claude; breaks caught: bundle in the bare run, run dirs kept).
Also `tests/test_check_task_result.sh` (check-task-result),
`tests/test_make_essence_bundle.sh`,
`tests/test_pack_essence_runs_for_local_user.sh` and
`tests/test_run_task_on_remote_claude.sh` (the runs above).

## Gotchas
- A copied Claude login can be refreshed during the run; the old
  refresh token may then stop working. The helper copies a changed
  login back (seen live 2026-12-09).
- Deny rules still apply with `--dangerously-skip-permissions`
  (live probe: `sudo -n true` and `gh --version` were denied).
- The Stop hook that keeps Claude working would force extra turns in
  `claude -p`, so essence runs keep only PreToolUse hooks.
