# Plan: workers on VPS2 (#319) -- two workers (claude5, claude6) as a crash-recovery test, decision 0088 (#831)
<!-- Index: Two workers on VPS2 (#319) || live (claude5); follow-ups #623, #624, #626, #630 -->

Status: building: step 7 left. Live (claude5) after #620 (2026-12-15). Built since: office watchdog for remote hosts (#471) and remote WIP save on stop (#630). Left (live, not a worker card): a live stop-all test, exam and pilot (#623 exam tool built). Other follow-ups: #624 (tar on VPS2), #626 (status JSON). Draft 2026-12-13 CST, revised after a fresh-subagent review. User ask (#319): "Can we try two workers" (VPS2), plus "stop all" must stop them too, and the office watchdog (#332) must check them.

## Facts (checked 2026-12-13 23:20 CST over ssh as `claude` on VPS2)
- AlmaLinux 10.3, 1 CPU, 955 MB RAM (637 MB available idle), 1024 MB swap (exists already), 17 GB free disk.
- Users today: `deploy` (passwordless sudo, key held here), `claude` (no sudo, linger on), `claude-ro`.
- No gh, git or tmux installed; python3 is.
- Here, a route is: router `tools/route-cards-to-workers` -> `tools/route-start WORKER CARD` (builds the prompt with the DATA fence and `worker_card.refusal`, prints `PID STARTTIME`) -> worker writes `CARD.out` / `.err` -> router reads `FLAG:` / `DECISION:` lines and the exit code (137 = OOM, retry later). `route-stop` checks argv + group leader, SIGTERM, 10 s, SIGKILL. `leaders()` sweeps `/proc` for orphans. Status files: `~/.local/state/claude-setup/status` per worker, read by the comms app and the watchdog. PR lookup (`route-prs`) uses this server's `gh`.

## Design
1. One brain. Router, PR lookup, refusal checks, watchdog and stop-all stay here. VPS2 runs only workers plus a fixed control script. The PR lookup and `--fix` handling stay here too; `--fix` reaches VPS2 as prompt text, never as a flag.
2. Roster file `~/.config/claude-setup/workers`: lines `HOST USER MAXCONC` (`local` = this server). VPS2 starts with MAXCONC 1 per host. Missing file = old behaviour (`ROUTE_WORKERS`). Remote use sits behind a flag (`ROUTE_REMOTE=1`) until step 6.
3. Control account `ctl` on VPS2 (no password, no shell use except the forced command). Its only key, in authorized_keys: `restrict,no-pty,from="HOME_IP",command="/usr/local/libexec/claude-setup/worker-ctl"`. `claude` on VPS2 gets no key from here. Source: `man sshd`, AUTHORIZED_KEYS FILE FORMAT (`command=` ignores the client command and exposes it only in `SSH_ORIGINAL_COMMAND`; `restrict` turns off forwarding, PTY and `~/.ssh/rc`).
4. `worker-ctl` (root-owned, fixed path) parses `SSH_ORIGINAL_COMMAND` strictly: split on spaces, no `eval`, no `sh -c`, USER from the allow-list file, CARD matches `^[0-9]+$`. Verbs:
   - `start USER CARD`: finished prompt on stdin, capped at 64 KB; writes it to a 0600 file owned by the worker under the worker's `~/.local/state/claude-setup/routes/`; takes a per-user lock (flock); prints `PID STARTTIME`.
   - `status [USER]`: per card pid + /proc start time, plus the worker's status JSON (for the app and the watchdog).
   - `result USER CARD`: `CARD.rc` (the launcher writes the exit code), the `.out` text capped at 256 KB, and the last 50 lines of `.err`.
   - `stop USER [CARD]`: WIP push first (#326), then the unchanged `route-stop` logic (argv check, group leader, TERM, 10 s, KILL). It refuses a recycled pid.
   - `sweep`: lists worker processes that have no live route, so the router can kill orphans after a crash.
   `ctl` may run only the fixed launcher and route-stop as each worker (a sudoers rule, decision 0053 pattern).
5. Worker users (names picked at gsu time): no wheel, home 700, linger. `claude` and `ctl` cannot read worker homes except the status dir (ACL, as here).
6. ssh options from here: `BatchMode=yes`, `ConnectTimeout=10`, `ServerAliveInterval=15`, host key pinned in known_hosts (fleet-deploy item 6). Host down -> the router marks it down, keeps the card's route row, and never starts a second copy until `status` says the old run ended.
7. Memory (corrected 2026-12-14: local slices peak 451-600 MB, claude4 had 1 oom_kill at 600M, so 420M is too low; VPS2 has 955 MB = ONE worker at MemoryHigh 450M, MemoryMax 600M; no MAXCONC 2 on this size): originally slices MemoryHigh 300M, MemoryMax 420M per worker, plus a cap on the user slice. Measure idle `claude -p` RSS on VPS2 before the pilot. Raise MAXCONC to 2 only after a week with MemoryPeak under 300 MB each and no 137s. A 137 exit never counts against the card.
8. Limits (answered on #319, 2026-12-13: same account): VPS2 workers log in with the same Claude account as claude2-4, so the router's `limits_high` guard already covers them (shared 5-hour/weekly limits); no separate limits read. Heartbeat (`beat()`) and `worker-alarm` include remote workers.
9. Bootstrap (one time, security boundary): step 3 admin changes use the existing `deploy` key with a sudo plan the user approves. Record the exception in a decision record. Right after step 3, the plan asks the user to remove that key from here (fleet-deploy.md #68 is the long-term path).
10. Tokens: per worker, fine-grained, claude-setup-public only, contents + pull requests, 90 days, expiry reminder card. Stored in the worker's gh config, never in argv or in the environment the card prompt sees.

## Steps (each with a test; stop and report on failure)
1. `worker-ctl` + launcher + tests in a container: allow-list, bad verb, bad CARD, 64 KB cap, per-user lock (two concurrent starts), stop refuses recycled pid, result after a kill, sweep, forced-command abuse (`ssh host 'id; bash'`, scp, port forward all refused).
2. Router changes behind `ROUTE_REMOTE`: roster with MAXCONC, remote start/status/result/stop/sweep over ssh. Fake-ssh tests: local roster, remote roster, host down mid-run then back (no second copy), timeouts, 137 retry, clock skew (VPS2 start times only compared with VPS2 `/proc`). Protected paths: PR for the manager's OK (decision 0068).
3. (Done differently, decision 0062: role `vps_remote_workers`, run by deploy-fleet with one approval.) Was: sudo plan on #319 (user's yes): packages gh git tmux; `ctl` + worker users; slices; sudoers; worker-ctl install; key line. Run, log in the server changelog, verify each line. Then ask to remove the `deploy` key from here.
4. User: tokens + Claude logins. Tooling done (#468): role installs the login scripts; `tools/login-remote-worker HOST USER`; gsu plan `wiki/howto/gsu-login-vps2-claude5.plan.md`. Waits for the user to run it.
5. Setup as each worker (clone, git identity, rules, board.env) = `setup-worker-account` run remotely, then `--check`. Done inside `login-remote-worker` (#468); rules sync and board.env are not needed remotely (see wiki/howto/login-remote-worker.md).
6. Stop-all and watchdog (#332) read the roster; stop-all shows per-host results ("VPS2: unreachable" in red). Test stop-all against a live remote worker before any pilot. Stop-all part done (#470: `tools/stop-all-claude` shares the router's `roster()` and `ssh()`; a down host is reported and no longer blocks the local stop; remote WIP is not saved yet). Open: watchdog (#332), the live test.
7. Exam (`tools/run-worker-exam`) and one pilot card each with `ROUTE_REMOTE=1`, then they join the roster for real.

## Phases (each one worker-ok card, in this order)

1. `worker-ctl`, launcher and tests (built: #185).
2. Router changes behind `ROUTE_REMOTE` (built: #433).
3. Role `vps_remote_workers` (built: #185).
4. Tooling for tokens and logins (built: #468).
5. Remote account setup inside `login-remote-worker` (built: #468).
6. Stop-all, office watchdog and remote WIP save (built: #470, #471, #630).

Not in this list (the user, gsu or live remote hosts): the token and Claude login on VPS2 (step 4), the live stop-all test, the exam run and the pilot card per worker (step 7; the exam tool is built, #623). Follow-ups #624 and #626 are their own cards.

## Risks
- VPS2 down or ssh broken: host marked down, route row kept, no double start; other workers continue.
- OOM: 137 = retry later, card not penalized.
- Control key leak: forced command + from= limit it to start/status/result/stop/sweep of allowed workers; rotate the key (Undo).
- Router DB and VPS2 disagree after a crash: `sweep` + `status` reconcile.

## Undo
1. Run stop-all (stops remote workers, pushes WIP).
2. Remove the roster lines (or unset `ROUTE_REMOTE`); the router falls back to local workers.
3. On VPS2 (sudo plan): remove the `ctl` key line and account, worker-ctl, sudoers file, slices; `loginctl disable-linger`, `userdel -r` the workers; remove packages if unused; leave the existing 1 GB swap.
4. Here: delete the control key pair and its known_hosts pin.
5. User revokes the worker tokens: https://github.com/settings/personal-access-tokens

## Exam for remote workers (#623)

`tools/run-worker-exam` sits a remote worker (roster HOST other than `local`) with worker-ctl's existing verbs, no new verb: `start USER CARD` with the brief as prompt, `result USER CARD` until it ends, `stop` on timeout. CARD is a reserved id from 900000000 up; the router's remote sweep skips it (it is not a card, so it would otherwise count as a crash orphan). The worker prints its diff between `BEGIN-EXAM-DIFF` and `END-EXAM-DIFF`; the hidden tests run on the exam host as for local workers. Limits: the worker must be idle (a busy worker fails the exam run), and the diff travels as model text, so a mangled diff fails closed ("diff did not apply").
