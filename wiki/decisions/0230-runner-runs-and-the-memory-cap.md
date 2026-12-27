# 0230: worker runs from runner.service and the memory cap
<!-- Index: 0230: worker runs from runner.service and the memory cap (#1728) || accepted, only if the live check fails -->
Topics: workers systemd

Status: accepted 2026-12-26 by the manager (#1728, card #3296), conditional on the MK result. It takes effect only if the MK live check fails; if MK passes, nothing changes.

## Context
[0229](0229-runner-keeps-runs-alive.md) keeps runs inside runner.service and says (0229 line 46): "The cgroup stays, so MemoryMax still bounds the runs." The open question: does the sudo path move each run out of that cgroup? The path is tools/as-worker (calls sudo) -> PAM -> pam_systemd. Quoted word for word, with evidence:

- sudo opens a PAM session for each command (man sudoers, setting pam_session; the card cites man sudo, but on this host, sudo-1.9.17, the sentence is in man sudoers): "On systems that use PAM for authentication, sudo will create a new PAM session for the command to be run in." It adds: "If PAM session support is disabled, resource limits may not be updated for the command being run." Default: on.
- /etc/pam.d/sudo, line 5 (checked on this host): `session    include      system-auth`
- /etc/pam.d/system-auth, line 32 (checked on this host): `-session    optional                                     pam_systemd.so`
- man pam_systemd, item 3 of "On login": "A new systemd scope unit is created for the session." Also: "the first concurrent session of the user" gets "an implicit per-user slice unit below user.slice".
- The "Existing logind session ID ... used" note from the card was NOT found in man pam_systemd (systemd-257-33) nor in man sudo or sudoers on this host. It is not quoted here. The nearest text is for $XDG_SESSION_ID: "Each ID will be assigned only once during machine uptime." Whether a run reuses a session is not shown by the man pages.
- modules/runner/run-task:158: "No user bus for worker accounts, so the limit is prlimit --as (address space) plus timeout, not systemd-run."
- modules/runner/runner.service.draft:24: `MemoryMax=1G`

Reading: if pam_systemd puts the run in a new session scope under user.slice, the run leaves runner.service, and its MemoryMax no longer bounds it. That is a reading of the man pages, not a measured result. The MK check (a live check that a run started through as-worker stays in the unit's cgroup) has not run live yet.

## Options
- (a) A sudoers Defaults line that turns off pam_session for the manager's worker runs, e.g. `Defaults>claude2,claude3 !pam_session` (Runas form, man sudoers: "commands being run as a specific user (`Defaults>runasuser`)"; the worker list is an example). Cost: one line, no new code. Root change: a new file under /etc/sudoers.d, checked with visudo -c. Needs the user's gsu approval (sudoers is a security boundary). Side effects (man sudoers): no new PAM session for those runs, so "resource limits may not be updated" (pam_limits), no session scope and no /run/user setup by pam_systemd, no session logging by other session modules. run-task already says workers have no user bus. Note: if pam_session, pam_setcred and use_pty were all off, sudo would exec directly; only pam_session is turned off here. Other Defaults would be checked in the test.
- (b) A MemoryMax drop-in on each worker's user slice (user-UID.slice.d/memory.conf, systemd.resource-control: MemoryMax "is the last line of defense"; MemoryHigh is the main control). Cost: one drop-in per worker (up to 8 accounts) and daemon-reload. Root change: root writes the files. Needs gsu. Effect: the cap covers ALL sessions of that worker, including its own interactive sessions and its user manager, not only runs; a run no longer shares one budget with the others but with the worker's whole slice. A kill hits whatever the OOM killer picks inside the slice.
- (c) Each run as its own transient system unit (`systemd-run --collect` with MemoryMax set) or a template unit per account, as 0229 option (d) (runner-task@.service). Cost: the most moving parts; dispatch must start units as root. Root path needed: a sudoers rule or a polkit rule for starting the unit (a per-run privilege path), plus the template file. Needs gsu. Gives a real per-run MemoryMax and clean status. 0229 named it as the next step.
- (d) Keep `prlimit --as` plus `timeout` as the only cap. Cost: nothing. No root change, no gsu. But RLIMIT_AS (man prlimit: "--as: Address space limit") counts virtual address space per process, not resident memory (RSS) of the whole group. A Node process maps far more than it uses, so the limit is either too tight (runs die) or too loose, and a run can start many child processes, each with its own limit. It is not MemoryMax, which counts the cgroup's total memory (man systemd.resource-control: the "memory.max" attribute) and invokes the OOM killer inside the unit.

## Choice
Only if MK fails: (a), scoped to the worker accounts with `Defaults>` Runas.

## Why
- It is the smallest root change (one line) and keeps 0229 intact: runs stay in runner.service, so the MemoryMax already in the unit applies and nothing else is added.
- (b) caps the wrong thing (a whole user slice, interactive use too) and needs a file per worker; (c) adds a per-run privilege path, which is the most to review and defend; (d) is not a memory cap.
- (a) is also what the sudo maintainer suggested when asked how to stop systemd behaviour caused by sudo's PAM session (see Sources).
- The cost is unknown limits for those runs. The test after (a): run a worker through as-worker, read /proc/PID/cgroup, and compare it with the unit's cgroup.

Follow-up card (to open only if MK fails): "Sudoers Defaults>workers !pam_session so runs stay in runner.service (needs gsu)". It writes the sudo plan, the gsu step, and the cgroup test above.

## Sources
Man pages on this host: man sudoers (pam_session, Defaults forms), man pam_systemd, man systemd.resource-control, man prlimit. Cards: #1728, #3296 and decision 0229.

Community opinion, not official docs. Reddit: asked via broker (3 queries); none of the returned threads covers sudo, pam_systemd or MemoryMax, so Reddit gives no evidence for or against (a). Only side notes apply (r/linux thread on per-app memory totals): cgroup `memory.current` includes page cache, so it runs high and a cap check should not read it as RSS; `systemd-cgtop -m` shows per-cgroup totals. The r/linuxadmin and r/sysadmin results were off topic (per-job /tmp isolation, unrelated CVEs). Stack Exchange: a standard web search found no matching question, so none is cited.
- sudo-users list, Todd Miller on sudo and systemd cgroups (2019): "You could try disabling pam_session and pam_setcred" with `Defaults !pam_session, !pam_setcred`. https://sudo.ws/pipermail/sudo-users/2019-February/006177.html . Backs (a); the thread is about a behaviour change, not about MemoryMax, and was not tested here.
- Gentoo bug 592616: the sudo PAM file pulls in session modules, so a daemon's scripts create and tear down systemd sessions. https://bugs.gentoo.org/show_bug.cgi?id=592616 . Same cause as the Context.
- pam_systemd upstream man page (257): https://www.freedesktop.org/software/systemd/man/257/pam_systemd.html
- A GitHub search (web search engine, "sudoers !pam_session ... github") found no project that solves this; only man pages and bug trackers. Nothing was adopted or installed.

## Revisit
When MK has run live: if it passes, mark this record unused (supersede it). If (a) is applied and a run still leaves the cgroup, supersede with (c).
