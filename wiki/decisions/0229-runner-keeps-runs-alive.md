# 0229: runner.service keeps runs alive past the oneshot pass
<!-- Index: 0229: runner.service keeps runs alive past the oneshot pass (#1728) || proposed -->
Topics: workers systemd

Status: proposed (#1728, card #3286). The manager accepts or supersedes it.

## Context
The draft unit is a oneshot, and dispatch starts each run in its own session. Quoted word for word:

> Type=oneshot (modules/runner/runner.service.draft:18)

> start_new_session=True (modules/runner/dispatch.py:95)

A test on this host (kept output 20261226-085804-nYHt99.txt) gave:

> default: unit inactive, child pid 3772293 alive: no

> killmode-process: unit inactive, child pid 3772306 alive: yes

So a run dies when the pass ends, unless KillMode=process. The man page (man systemd.kill):

> If set to control-group, all remaining processes in the control

Lesson 2048 found the same for setsid children: "a setsid child of a oneshot unit still dies with it". Lesson 2255: "A systemd user manager keeps the groups it started with."

Other facts:
- The draft says (modules/runner/runner.service.draft:6): "replace USER with the worker user (3 places)".
- modules/runner/run-task:14: "manager account, makes every hub call)".
- Host state, quoted from the card: "manager account Linger=yes"; "missing unit runner.timer: state inactive".
- The runs are long (claude -p), so the pass must not wait for them.

Not re-run: the test above is quoted, not repeated here.

## Options
- (a) KillMode=process on the oneshot unit. Cost: one line. man systemd.kill: "If set to process, only the main process itself is killed (not recommended!)." and "this allows processes to escape the service manager's lifecycle and resource management, and to remain running even while their service is considered stopped". The man page also says "Processes remaining alive after stop are left in their control group", so the children stay in the unit's cgroup and MemoryMax still covers them. Risk: the unit shows inactive while runs work, so liveness must come from run-task lock files.
- (b) A long-running Type=simple dispatcher with its own loop. Cost: a rewrite of the pass into a loop (sleep, signals, restart), and the timer goes away. Runs stay children of a live unit, so nothing escapes. Most code and the biggest change from the draft.
- (c) dispatch starts each run-task with `systemd-run --user --collect` and waits for systemd-run (Fix line of lesson 2048: run it with subprocess.run and wait, a Popen'd one is killed first). Cost: needs a user manager for the worker user (linger, a root step) and the sg wrap for the hub socket (lesson 2255: the user manager lacks groups added after login). Gives per-run cgroup limits and clean status. Most moving parts.
- (d) A template system unit per run (runner-task@.service). Cost: root writes the template, and dispatch needs rights to start units: a sudoers rule or a polkit rule. That is a security-boundary change and a per-run privilege path.

## Choice
(a) KillMode=process on runner.service.

## Why
- It is the smallest change and the one the test proved (child alive: yes).
- (b) rewrites working code; (c) adds a user manager, linger and the sg wrap; (d) adds a privilege path.
- The cgroup stays, so MemoryMax still bounds the runs. The man page warning is accepted knowingly, because the runs must outlive the pass.
- Run state already lives in run-task lock files, not in the unit state.

Follow-up card needed (not part of this record): add KillMode=process to runner.service.draft, update the installer and its steps file, and fix the draft comment about the worker user (the "replace USER" line), then test with the same kept-output check.

## Sources
Community opinion, not official docs. Reddit could not be checked (no access, rule 7). Server Fault and Stack Overflow were refused by the search tool. Unix.SE was reached through the Stack Exchange API (#3287). Its search found no question on KillMode=process itself, so the one answer below is only partly on point:
- Unix.SE, "systemd service runs without exiting" (score 54, answer score 104): https://unix.stackexchange.com/questions/308311/systemd-service-runs-without-exiting . The top answer says oneshot is for "a short-lived process that is expected to exit" and a long-running process fits Type=simple. This backs option (b) and the cost of (a): a oneshot is not meant to hold long jobs. It does not decide between them.
- systemd-run man page, the transient unit route: https://www.freedesktop.org/software/systemd/man/260/systemd-run.html
- A Nix user describes using systemd-run to queue long processes (informal): https://gist.github.com/djanatyn/fa32a7e5527f26f698284c71e94debc2
- GitHub issue, a timer-driven oneshot killed detached children and KillMode=process fixed it (same finding as option (a)): https://github.com/coleam00/ai-software-factory/issues/59
- GitHub search for an existing dispatcher built on systemd-run found no matching project, only man pages and gists. Nothing was adopted.

## Revisit
If runs need per-run limits or status, or if left-over runs pile up in the cgroup, supersede with option (c).
