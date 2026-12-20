# Plan: claude3 and claude4, and I become manager (#262, #239)
<!-- Index: More workers: claude3/4, manager role (#262) || 2 new worker users, max 2 running, I only review -->

Status: done 2026-12-16 as far as repo code goes (claude3 and claude4 exist and route; steps 1, 3, 5-8 built; steps 2 and 4 are one-time user/gsu actions, already live). Reviewed 2026-12-12 (fresh subagent, 12 findings folded in). 2026-12-13: step 1 done (tools take a worker name; 3-worker router test M1-M3, exam EXAM_WORKER); step 2 gsu plan sudo-plans/275-claude3-claude4.md asked on #262. The user, #239: "spin up Claude's 3 and 4 in the new ticket and promote yourself to manager? So your status should never show direct work but just reviewing Claudes 2 3 and 4's work and reflecting on how to improve processes to reduce the tokens and time you spend working". #262: RAM is now 2.5 GB. 2026-12-14: step 8 draft script done (#479): `tools/draft-weekly-process-note` (read-only, prints a draft). Step 8 timer built (#517): `weekly-process-note.timer` (Mon 08:00 Chicago) runs `run-weekly-process-note.sh`, one secretary alert per ISO week.

## Memory budget (checked 2026-12-12 23:57 CST, `free -m`, `ps`)
- Total 2462 MB, swap 512 MB. With no worker running, about 780 MB is used: me (claude) about 400 MB, so the OS and services take about 390 MB.
- Workers claude2/3/4: MemoryHigh 450M, MemoryMax 600M (claude2 is lowered from 550/700). Router: at most 2 running at once (`ROUTE_MAX_RUNNING=2`).
- Worst case: me 700 + 2 x 600 + OS 400 = 2.3 GB, which is under RAM, with swap spare. My `claude -p` PR reviews count as mine.
- Verify first: a routed worker must sit in `user-UID.slice`, not in my scope (`/proc/PID/cgroup`). Otherwise the caps don't apply. Test asserts it.
- An OOM kill (exit 137) means "retry later", not a failure, so it never strips `worker-ok`.
- Raise to 3 running only if a week of MemoryPeak per slice stays under 450 MB.

## Steps
1. Generalize, with tests and a mutation each:
   - `tools/as-worker USER STEP CMD`; as-claude2 stays as a wrapper.
   - audit-as-worker, sync-worker-rules, report-worker-signals and grade-worker-pr take a worker name (per-worker data).
   - Router: leaders(), sweep(), route-prs and route-start read the worker list. Orphan test with 3 workers.
   - The sudo-probe hook blocks bare `sudo -u/-iu/-g`, `su` for every worker.
   - claude-user module and `prepare-claude-first-run.sh --bypass` take a username.
2. gsu plan (the user's yes at the grant), per worker:
   - user (no wheel, home 700, linger), slice caps above;
   - sudoers rule claude -> USER via the fixed path, plus the `Defaults>USER log_output, log_subcmds` line;
   - gh, the login script, first-run answers, bypass settings (backup first).
   One changelog row per step, with evidence.
3. As each worker (no sudo), each with a verify line:
   - status hook copied, sha256 equal to the module;
   - ACLs for my status reader;
   - clone, git name/email USER;
   - CLAUDE.md via sync-worker-rules --fix;
   - test port base per worker: skipped (2026-12-13); #271 (tests pick a free port) replaces it.
   Done 2026-12-13 by `tools/setup-worker-account USER` (all steps, then OK/FAIL lines; `--check` = verify only).
   #713: step 8 also writes the worker's ~/.config/claude-setup/board.env (REPO=, PUBLIC_REPO=, no token). Live accounts: no root needed, just re-run `tools/setup-worker-account claudeN` for each worker (idempotent), then check for "OK   board repo".
   Then add the status dir to both comms-app.env (mode 600, restart) and board.env.
4. Logins, done by the user:
   - a GitHub fine-grained token per worker (claude-setup-public, contents + pull requests, 90-day expiry noted on the board), exact clicks on #262;
   - a branch ruleset so a worker token can't push to main. Test: a push to main is refused.
   - Claude login: never copy my credentials (one refresh token shared by 4 processes logs some out). Do it the way claude2 was done: OPEN, ask on #262.
   - Update 2026-12-13: the user chose `claude setup-token` (1-year token, https://code.claude.com/docs/en/authentication). It runs in tmux as the worker; the user approves the link; the token is stored by the worker without passing through me.
5. Exam gate: `tools/run-worker-exam` pass, then one pilot card, then the worker joins ROUTE_WORKERS.
6. Router cap:
   - counts only `running` rows, also for feedback restarts;
   - rotates the worker order (fairness);
   - two cards that touch the same file, like wiki/README.md or lessons.md, never run at once. The second waits, and I apply PRs oldest first.
   Tests:
   - 2 running + 1 idle -> none start;
   - a restart at the cap waits;
   - claude3 and claude4 in one run;
   - a stale row;
   - --stop-all and --dry-run;
   - a mutant without the cap.
7. Manager role (policy, checked by a weekly self-audit, not a hook):
   - My status shows only these kinds: `review` (worker PRs), `process` (process fixes, weekly note), `gate` (sudo, secrets, publishing, user decisions, ship, incidents), `triage` (labelling cards).
   - Every Queued card is triaged: `worker-ok`, or gate (mine), or Waiting on user. No ownerless cards.
   - A worker's DECISION or failed card goes back to triage.
   - Run weekly: `tools/audit-manager-role` (report only; prints FAIL lines or "ok: N cards checked", exit 1 on FAIL; env BOARD, FLAGS, ISSUES; rule 3, #617: open issues not on the board). Progress 2026-12-14: script and test done (#482); the weekly timer is the health check `manager-role` (every 168h, alert only, #539).
8. Weekly process note on #239: tokens and minutes per card per worker, my review minutes per PR, and one change to cut them. Usage guard: routing stops at 80% of the weekly limit, so my review budget stays.

## Undo
- gsu: userdel -r claude3/claude4, remove the sudoers files and Defaults lines.
- Me: remove the ACLs and the env entries; ROUTE_WORKERS back to claude2.
- The user revokes the tokens.

## Login (decided)
- Answered 2026-12-13 (#239): "1) yes: setup-token + prefilled links". Each worker gets its own `claude setup-token`; I post the link on #262 when the user exists.
