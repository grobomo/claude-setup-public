# 0031: gh shim loop ate RAM; web app and manager down ~70 min
<!-- Index: RCA 0031: two stacked gh shims looped, OOM killed the web app and manager (#1612) -->

Found: 2026-12-19 20:15 CST, user issue #1612 ("Web app down", no reply in 45 min) and the "manager down 30 min" alarm. Fix: cards listed under Prevention.

## Symptom
- Web app (comms-app) down from 19:18:54 CST.
- Manager tmux pane dead; restarts at 19:22, 19:27, 19:32 died within seconds; the restart backoff stopped trying at 19:37.
- Nobody answered the user for 45+ min.

## Timeline (CST)
- 19:14: 1279 MB free, PSI full 0.02.
- 19:17:36: manager runs the PR 1191 test with the PR shim on PATH.
- 19:18:54: comms-app killed (SIGTERM).
- 19:19:31: router, sweep, board killed.
- 19:22-19:32: 3 manager restarts, all die within seconds.
- 19:29: 53 MB free, swap full.
- 19:37:32: backoff stops restarting.
- 20:12:34: hog scope ends (2.1G peak).
- 20:25:37: comms-app restarted, HTTP 200.

Sources: `journalctl --user` (memory-pressure check lines, scope "Consumed" line), `systemctl --user show comms-app`, `~/.local/state/claude-setup/claude-work.log`, the gh shim call log `calls.tsv`, the manager transcript (last tool call 19:17:36, never returned).

## Cause chain
1. Why was RAM gone? Reviewing PR 1191 (card #1473), the manager ran `PATH=$W/tools/gh-shim:$PATH gh ...`. The manager's PATH already starts with main's shim (`start-claude-work.sh` lines 42-43). Two shim copies were now on PATH.
2. Why did two shims loop? Each shim finds "real gh" as the first PATH entry whose realpath is not ITSELF. The PR shim found main's shim; main's shim found the PR shim. They exec'd each other forever. The PR shim also forks a stderr filter on every pass, so processes and RAM grew.
3. Repro (sandbox, fake gh): stacked shims timed out (rc 124), real gh never reached, 50 processes and 593 MB after 4.5 s. Each shim alone: real gh reached, rc 0. The call log shows about 1100 calls/min from 19:42 to 20:12.
4. Why did the web app die? With swap full and free RAM under the earlyoom threshold (8%), earlyoom sends SIGTERM. comms-app has OOMScoreAdjust=200, so it is a preferred victim. `systemctl --user show`: ExecMainCode=2 (killed), status 15, no "Stopping" line (signal from outside systemd). earlyoom as sender is very likely but not proven: its log is in the root journal, which this user cannot read.
5. Why did it stay down? `Restart=on-failure`; systemd treats SIGTERM as a clean exit (Result=success), so it never restarted. See systemd.service(5), "SuccessExitStatus=" (SIGHUP, SIGINT, SIGTERM, SIGPIPE count as success): https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html
6. Why did the manager stay down? The loop kept running without its parent, so each fresh manager was killed too. After 3 starts in an hour, the backoff stopped for good.

## Why tests missed it
`tests/test_gh_shim_hint.sh` tests one shim on PATH. No test stacks two shim copies, which is exactly what reviewing a shim PR does.

## Why nobody noticed sooner
- The memory-pressure check (`checks.conf`: fail only on PSI full avg60 > 25) said "ok" at 53 MB free with swap full; PSI peaked at 5.09.
- The memory-hogs logger lists processes, not scope totals, so it named a 32 MB root process, not the 2.1 GB scope.
- The only party who answers users is the manager, which was down.

## Fix (done)
- comms-app restarted 20:25:37 CST; HTTP 200 checked.
- PR 1191 sent back: the shim must skip ANY shim copy (env marker or header check), not only itself.

## Prevention (cards)
- Shim guard in main's shim too, plus a stacked-shim test.
- comms-app restarts after SIGTERM/SIGKILL; earlyoom avoids it.
- Memory cap for manager tool commands (scope MemoryMax/TasksMax).
- Memory check also fails on low free RAM and full swap.
- Backoff keeps retrying with longer gaps; never stops for good.
- Hogs logger reports scope totals.
- Optional (gsu): let the manager read earlyoom's log.
