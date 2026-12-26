# claude/role-agents

Role agents with memory (#978). Plan: wiki/plans/role-agents.md (PR 739, not on main yet)

Status: phase 1, the CI failure watcher (#983); phases 2 and 3, the runner with memory (#984, #986); phase 4, the trigger (#989); phase 5, board filing (#988, below); phase 6, the install script (#991, First-time setup below). Also the planner (#999, phase 5 of wiki/plans/auto-refill-queue.md, below).

## Parts

One bullet per file or folder here.

- `README.md`: this page.
- `close-recovered-ci-cards.py`: finishes the CI role's infra, flake and main-regression cards once every job that failed in the card's Runs (key middle if unreadable) passed 3 times on main since (clock job `close-recovered-ci-cards`, hourly, #2741). Test: `bash tests/test_close_recovered_ci_cards.sh`.
- `file-role-cards.py`: files a role agent's cards on the board (Filing below).
- `install-role-agents.sh`: installs and uninstalls the units (First-time setup).
- `refill-backlog-from-plans.py`: the planner, no LLM (Planner below).
- The planner runs from the clock (`modules/clock/user-jobs.d/role-agent-planner`, every 30 min, #2611); its old service and timer are gone.
- `roles/`: the prompt of each role (`ci.md`, `ux.md`, `example.md`).
- `run-role-agent.py`: the runner with memory (Runner below).
- `tests/`: the shell tests named in each section.
- `trigger-role-agent.py`: runs a role when its inbox has news (Trigger below).
- `ux-walker/`: the UX walker role agent, see its README.
- `watch-ci-failures.py`: the CI failure watcher, no LLM (below).

## First-time setup

User level, no root. Run from this checkout.

```
sh install-role-agents.sh --dry-run
sh install-role-agents.sh
```

1. `--dry-run` prints what it would do and changes nothing.
2. The install writes no units since #2611 (the planner runs from the clock; watch-ci-failures and role-agent-ci run from the clock job `ci-health` since #1889 and finish-deploy-requests from the clock since #2529 (`modules/clock/jobs.d/finish-deploy-requests`, every tick), and an install over an old setup disables and removes the old planner and other timers), then runs `systemctl --user daemon-reload` when it removed any.
3. Run twice: the second run changes no file and does not reload.
4. It refuses while `STATE_DIR/STOP-ALL` exists.

Check:

```
systemctl --user list-timers \
  'watch-ci-*' 'role-agent-*'
journalctl --user -u watch-ci-failures
```

Roll back (works even with STOP-ALL; also dry-runnable):

```
sh install-role-agents.sh --uninstall
```

It disables the 3 timers, deletes the 6 unit files, reloads. State under `STATE_DIR/roles` is kept.

Test: `sh tests/test_install_role_agents.sh` (fake `systemctl` on `SYSTEMCTL`; install/uninstall order, dry run, idempotence, STOP-ALL).

## Runner

```
python3 -I run-role-agent.py \
  NAME [--input FILE] [--dry-run]
```

- The prompt is `roles/NAME.md`, the role's memory (`summary.md` and the newest 5 journal entries) and the input text (stdin, or FILE), sent on stdin.
- One headless call, copied from the daily reflection: `systemd-run --user --scope` with a memory cap, `claude -p --restricted`, model sonnet, tools `Read,Grep,Glob` only, `--disallowedTools mcp__*`, `--strict-mcp-config`, `--permission-mode dontAsk`, max turns and max budget, `--output-format json`.
- `--add-dir` is the repo and `STATE_DIR/roles/NAME` only (the cwd is the latter). Never board.env, `~/.config/gh` or `~/.claude`.
- Env: `CLAUDE_BIN` (tests use a fake), `SCOPE_CMD` (empty = no scope), `STATE_DIR` (default `~/.local/state/claude-setup`). Skips with exit 0 while `STATE_DIR/STOP-ALL` exists.

## Answer format and checks

The agent answers `{"cards": [{"key", "title", "body", "labels"}], "summary": "...", "journal": {...}}` (a ```json fence is accepted). Bad JSON or a wrong shape: log and exit 2. The answer is untrusted (plan decision 8), so the runner:

- cuts titles to 100 chars and bodies to 4000;
- strips `@mentions` and control characters;
- keeps only labels `role:ci`, `ci`, `flake`, `infra` (per role: see `ROLE_CFG`; role `ux` keeps `role:ux`, `judgment`, see `ux-walker/README.md`);
- keeps at most 3 cards; drops a card whose title or key is empty.

It prints the cleaned cards and the memory it wrote (or would write) as JSON.

## Memory (plan decisions 2, 3, 8)

The agent has no Write tool; the runner writes its memory in `STATE_DIR/roles/NAME/`:

- `summary.md`: the agent's `summary`, replacing the old file. Rejected (old file kept, reason on stderr and in `rejects.log`) if empty, over 200 lines, or a line reads like an instruction: `ignore`, `disregard`, `you must`, `gh`, `sudo` (any case), `Bash`, `Write`, `Edit` (tool names, case-sensitive, so "write" in prose passes).
- `journal/YYYY-MM-DD-HHMMSS.json` (UTC): the agent's `journal`, cleaned. Keys `status`, `failures` (`[{run, class}]`, class one of `main-regression`, `flake`, `pr-own`, `infra`), `last_action`, `next_action`, `blockers`; other keys and bad failures are dropped; strings lose @mentions and control characters and are cut to 4000 chars.
- Writes are atomic (temp file + rename), so a crash never leaves half a file.
- `--dry-run` prints what would be written and writes nothing (not even `rejects.log`).

## Test

    sh tests/test_run_role_agent.sh

Uses a fake `CLAUDE_BIN`: good output, bad JSON, long title, @mention, unknown label, 5 cards to 3, empty key, flags and add-dir, STOP-ALL; memory: summary replaced, 201 lines and instruction lines rejected, journal cleaned, newest 5 entries in the prompt, dry run writes nothing.

## CI failure watcher (`watch-ci-failures.py`, no LLM)

Sees every failed CI run within about 10 minutes and queues it for a later triage run. It never calls Claude.

Each run (every tick by the clock job `ci-health`, via `continuous-work/run-ci-health.sh`, #1889):

1. One call: `gh api repos/REPO/actions/runs -X GET -f status=failure -f per_page=50`.
2. Run ids not in `STATE_DIR/roles/ci/seen.json` are new. For each: the failed job names (`.../runs/ID/jobs`) and a log tail (`gh run view ID --log-failed`), at most 150 lines and 20 KB.
3. One JSON line per new run is appended to `STATE_DIR/roles/ci/inbox.jsonl`: `run_id, workflow, branch, sha, event, created_at, url, failed_jobs, log_tail, triaged=false`.
4. `seen.json` keeps the newest 2000 ids.

Rules:
- First run ever (no `seen.json`): existing failures are marked seen, the inbox stays empty (no flood).
- gh or network error: one log line, exit 0, nothing written. The next run retries.
- `STATE_DIR/STOP-ALL` present: does nothing.
- A run whose log has expired still gets an entry, with `(no log: ...)` as the tail.
- Log text is untrusted data (CI logs can carry injected text); later phases never give it tool access.

Env: `CI_REPO` (OWNER/NAME; default the checkout's repo via gh, like `tools/report-ci-health`), `STATE_DIR` (default `~/.local/state/claude-setup`), `GH` (tests).

The `.service` and `.timer` here are installed by `install-role-agents.sh` (see First-time setup). To look by hand: `CI_REPO=OWNER/NAME python3 -I watch-ci-failures.py` (writes the state files).

Test: `bash tests/test_watch_ci_failures.sh` (fake `GH`, offline).

## Trigger (`trigger-role-agent.py`, no LLM itself)

Runs a role agent when its inbox has news (#989, phase 4).

```
python3 -I trigger-role-agent.py ci
```

Every 10 min (a job of the clock job `ci-health`, #1889). Steps, in order:

1. Entries in `STATE_DIR/roles/NAME/inbox.jsonl` with no `triaged` mark are new. None: exit 0, no output.
2. `STATE_DIR/STOP-ALL` exists: skip.
3. Cooldown: the stamp `last-run` is under 30 min old: skip. The stamp is written when a run starts, so a failed run also waits 30 min.
4. `tools/usage-pace` says `lean` or `triage`: log `pace MODE; skipping`. Missing or failing tool: run (fail open).
5. Run `run-role-agent.py NAME` with the new entries on stdin. Its stdout goes to `last-output.json` and to `file-role-cards.py NAME`. No filer yet (phase 5): log `no filer yet`, keep the file.

Only when the runner (and the filer, if present) exits 0 are the entries marked `"triaged": TIME`. inbox.jsonl is re-read and rewritten atomically, so entries the watcher added meanwhile stay (a rewrite in the same instant as an append can still lose it; the watcher would not re-add it, which is rare and acceptable). Triaged entries older than 7 days are dropped. Any failure: entries stay untriaged, retry after the cooldown. A filer failure also leaves them untriaged; the filer dedups (plan decision 6), so a retry is safe.

Per-role cooldown (#1057): `ROLE_COOLDOWN` in the script maps an inbox entry's `source` to a wait. Role `ux`: `weekly` 7 days, `deploy` 1 day; with several new entries the shortest wait counts. Other roles keep 30 min. A runner that exits 3 means "skipped: RAM": the trigger logs `skipped: RAM`, gives the stamp back, leaves the entries untriaged and exits 0, so the next tick retries. Entries for `ux` come from `tools/file-ux-walk-card` (`--weekly`, and `--deploy-check` at 300+ lines); the hourly `ux-walk-trigger` units (continuous-work, installed by `install-continuous-work.sh`) run the trigger, only once `roles/ux.md` exists.

Env (tests): `ROLE_RUNNER`, `ROLE_FILER`, `PACE_CMD` (empty = no pace check), `TRIGGER_NOW`, `STATE_DIR`.

The `role-agent-ci` job runs from the clock job `ci-health` (`modules/clock/user-jobs.d/ci-health`, #1889).

The role itself is `roles/ci.md` (decisions 4 and 5 of the plan).

Test: `sh tests/test_trigger_role_agent.sh` (fake runner, filer and pace).

## Filing (`file-role-cards.py`, #988)

```
python3 -I run-role-agent.py ci \
  | python3 -I file-role-cards.py ci
```

Phase 4 trigger must call exactly that pipe. Options: `--input FILE` (instead of stdin), `--dry-run` (print, call nothing).

- Re-checks each card (plan decision 8): runner caps and labels (imported from `run-role-agent.py`), no `@mentions`, max 3 cards.
- Key under 6 chars (or empty): skipped, logged to stderr. Shorter keys match worker names and labels in `board list`.
- Key not in the title: the title becomes `KEY: TITLE` (cut to 100, key kept), so dedup always matches (code, not the prompt).
- Dedup: skipped when the key (lowercased) is inside an open card line, as in `tools/report-ci-health`.
- Files `board add Queued TITLE -F BODYFILE` with labels `role:NAME`, `manager` and the allowed card labels, then queues one `role` item in `tools/secretary`.
- One line per card in `STATE_DIR/roles/NAME/proposals.jsonl`: time, key, issue (or `"dup": true`).
- Skips (exit 0) while `STOP-ALL` exists.

`role:NAME` is created first in the board repo (`gh label create --force`, once per run): `board add` needs existing labels.

Env: `BOARD`, `SECRETARY`, `GH` (tool paths, tests), `CI_REPO`, `REPO`, `STATE_DIR`.

```
bash tests/test_file_role_cards.sh
```

Leak check: `sh tests/test_no_temp_leak.sh` runs `tests/test_run_role_agent.sh` with an empty `TMPDIR` and fails if anything is left in it (#1000).

## Planner (`refill-backlog-from-plans.py`, #999, no LLM)

Keeps the worker backlog from running dry (phase 5 of wiki/plans/auto-refill-queue.md). Every 30 min (clock job `role-agent-planner`):

1. Skips while `STOP-ALL` exists, or within 25 min of its last run (the trigger's 30 min cooldown minus 5 min slack, so the 30 min timer is not skipped every other tick, #1077; stamp `STATE_DIR/roles/planner/last-run`).
2. Counts open backlog entries: wiki/plans/backlog.md plus `STATE_DIR/backlog-planner.md`, minus the `backlog:<id>` keys tools/file-standing-card recorded. At 2x the worker count (roster lines, else 1) or more: nothing to do.
3. For each plan in wiki/plans/ whose Status paragraph starts `planned` or `building` and has a numbered list under `## Phases`: the first phase not marked built. Built = the item says built/done/merged then a #N (`(built: #996)`), or the Status paragraph says `phase N ... built` (not `not built`).
4. Skips it when its entry (`## plan-STEM-N`) is already in either backlog, or an open card names `#PLAN phase N` (`board list`). Phases go in order, so a plan gives at most one entry.
5. Appends up to 3 entries (runner cap) to `STATE_DIR/backlog-planner.md`, titles cut to 100 and bodies to 4000, @mentions stripped. tools/file-standing-card files them after backlog.md's.

Why no LLM: the rules are exact, so a script is cheaper and has no prompt-injection surface. When a phase merges, mark it in its plan (`built: #CARD`), or the planner proposes it again once its entry is filed and its card closed.

Dry run (no flag) prints what it would add and writes nothing; `--apply` writes. `board list` failing: exit 1, nothing written.

Test: `bash tests/test_refill_backlog_from_plans.sh` (fixture plans, fake board).
