# Auto-scale workers to RAM (#636, phase A research)
<!-- Index: Auto-scale workers to RAM: research and plan || draft, #636 -->

Status: building: phase C enforcing (after shadow run) and phase E (app "waiting for RAM") left; A, B, D built (#639 #660 #661 #662). Decision draft:
[0073](../decisions/0073-auto-scale-workers.md).

Note: the "Plan:" comment on #636 was not readable from the
worker account (private repo). The goal below is rebuilt from
card #639; the manager should reconcile it with that comment.

## Goal
Run as many workers as the RAM allows, and never let a memory
spike freeze the server. Two separate jobs:
1. Admission: start another worker only if there is room.
2. Protection: if memory runs out anyway, kill the right
   thing early, before the box thrashes.

## Facts from this server (checked 2026-12-15)
- 2 CPUs, 2.4 GB RAM (free -m), 513 MB swap partition.
- Kernel has CONFIG_PSI=y but CONFIG_PSI_DEFAULT_DISABLED=y,
  and /proc/pressure does not exist. PSI is OFF; it needs the
  boot option `psi=1` and a reboot (kernel docs, below).
- cgroup v2 is mounted (cgroup2fs), memory controller on.
- Not installed: systemd-oomd (baseos, 257-33) and earlyoom
  1.9.0 (EPEL 10). Both are installable with sudo (gsu).

## Findings

### Official docs
- systemd-oomd only watches units that opt in with
  `ManagedOOMMemoryPressure=kill` or `ManagedOOMSwap=kill`;
  default is `auto` (does not watch).
  [systemd.resource-control](https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html)
- Defaults: pressure limit 60%, duration 30 s, swap used
  limit 90%.
  [oomd.conf](https://www.freedesktop.org/software/systemd/man/latest/oomd.conf.html)
- systemd-oomd needs kernel PSI. Its man page says without
  swap the system livelocks much faster, which can stop oomd
  reacting in time.
  [systemd-oomd(8)](https://www.man7.org/linux/man-pages/man8/systemd-oomd.8.html)
- PSI: "some" = some tasks stalled on memory; "full" = all
  non-idle tasks stalled (thrashing). Files give avg10, avg60,
  avg300 and a poll trigger (window 500 ms to 10 s).
  [kernel PSI doc](https://docs.kernel.org/accounting/psi.html)
- earlyoom: acts only when BOTH available memory and free swap
  are under 10% (default), SIGTERM first, SIGKILL under 5%;
  picks highest oom_score; has --prefer/--avoid regexes; no
  PSI, not cgroup-aware; MIT; v1.9.0 (2025-09-16).
  [earlyoom README](https://github.com/rfjakob/earlyoom)

### Community opinion (not official docs; web search only)
Reddit could not be checked: no access from workers. Queries
are in the PR body (broker); add its summary here when posted.
- Fedora devel thread (2020): PSI killing is weak without swap;
  earlyoom can be tuned for both cases.
  [thread](https://lists.fedorahosted.org/archives/list/devel%40lists.fedoraproject.org/message/VYGWLF7XSVUMQOZAVJKPLZCEYNZNBBIQ/)
- A desktop write-up: earlyoom reacts sooner than oomd under
  swap thrash (one anecdote, swap-heavy desktop).
  [gist](https://gist.github.com/davidar/243ca325716c4cca0baf14a7b3069857)
- openSUSE forum: a user stayed responsive after moving to
  earlyoom.
  [post](https://forums.opensuse.org/t/best-oom-manager-for-tw/170619)
- Fedora made systemd-oomd the default (desktop focus).
  [change page](https://fedoraproject.org/wiki/Changes/EnableSystemdOomd)
- Stack Exchange / Server Fault: the search engine found no
  direct thread; not checked further. Say so, do not invent.
- Common advice: run one of them, not both.

### Existing projects ("<topic> github" search)
None does "start workers while MemAvailable allows". Nearest:
- Memory-gated job start in a make job-runner patch (gist,
  old, would need adapting):
  [gist](https://gist.github.com/PF4Public/aa8fd7d23feacc27a957cd7ff348da2c)
- GNU parallel has a free-memory start rule (--memfree). From
  memory and a mailing-list thread, NOT verified here (parallel
  is not installed; man page not read):
  [list thread](https://lists.gnu.org/archive/html/parallel/2017-10/msg00004.html)
- Ansible controller sets forks from available memory; Slurm
  and LSF have memory-based scheduling. All too heavy for a
  3-worker box.
- memavaild (throttles cgroups via memory.high on low
  MemAvailable): a related protector, not an admission gate:
  [listing](https://awesome.ecosyste.ms/projects/github.com%2Fhakavlad%2Fmemavaild)
Any of these needs rule 6 review before use. Recommended: use
none; the gate is about 20 lines in the router.

## Design (proposal)

### Part 1: admission gate in the router (the core)
Before handing a card to a worker, read MemAvailable from
/proc/meminfo. Start a worker only if
`MemAvailable >= per-worker budget + reserve`.
- Per-worker budget: measured peak RSS of a worker (claude
  plus tests), taken from real data first (phase B: log
  MemAvailable per tick and per-worker RSS for a few days).
- Reserve: fixed floor for the manager, router and the OS.
- Needs no PSI, no reboot, no new package, no sudo. Works
  today. Decisions are logged (which gate, numbers) so the app
  can show "waiting for RAM".
- Hysteresis: need budget + reserve + margin to START, but a
  running worker is never stopped by the gate (no flapping).

### Part 2: protector (backstop)
Recommended: earlyoom from EPEL, with `--avoid` for the
router/manager and `--prefer` for worker test processes.
Why not systemd-oomd here: PSI is off (reboot + kernel arg
needed), swap is small, and oomd kills whole cgroups, which
needs per-unit settings. earlyoom works now on MemAvailable
and swap. Revisit oomd if the project later enables psi=1.
Install only after rule 6 review and a gsu plan (needs sudo).

### Part 3: kernel OOM stays as the last resort
Tune nothing yet. Set `oom_score_adj` so the manager and router
are killed last (a service setting, no sudo).

Done for local workers (#811): every process started at 200, so the
kernel picked by size and the manager's claude was often the biggest.
A process may raise its own oom_score_adj but lowering needs
CAP_SYS_RESOURCE (man 5 proc_pid_oom_score_adj), so tools/route-start
starts a worker's claude with `choom -n 600 --` (util-linux). Env
ROUTE_OOM_ADJ sets the value; 0 or empty turns it off. No choom: one
line in the run's .err, start as before. Check: `cat
/proc/PID/oom_score_adj` on a worker claude (600; manager stays 200).
Remote workers (#814): worker-launch wraps its RUN the same way; it is
root-installed, so a deploy-fleet request (card 814) reinstalls it.

## Phases
1. Research: oomd vs earlyoom, findings and design in this page (built: #639).
2. Measure: log MemAvailable and worker RSS per tick, no behavior change (built: #660, #662).
3. Enforce the admission gate in route-cards-to-workers, with tests (fake meminfo file) and a mutation check. The gate runs in shadow mode today (#660, decision 0077); read `tools/report-admission-shadow` (#815, how-to: wiki/howto/router-admission-shadow.md) first, then turn enforcing on only when its numbers support it.
4. earlyoom: rule 6 review, gsu plan, install, config in repo (built: #661, installed by gsu 2026-12-15).
5. App: show "waiting for RAM" on the board (built: #875, ram_wait in serve-comms-app.py: last admission row says refused for RAM -> line on the top Queued card without a manager or blocked label).

## Open questions (for the manager)
1. Is 2.4 GB the permanent size, or will the server grow?
2. Accept earlyoom (EPEL) as a new third-party part?
3. Reconcile with the #636 "Plan:" comment (not readable here).

## CPU signal for the admission gate (#622, doc only)
Memory is not the only limit: on 2 CPUs, three busy workers
plus a test suite kept the 15-min load near 2x the CPUs
(card #622). Add a second test to Part 1:

Do not start a worker while `loadavg / ncpu > MAX_LOAD_PER_CPU`
(default 1.5; setting in the router config).
- Read the 5-min value (field 2 of /proc/loadavg, man 5 proc).
  The 1-min value flaps on every build; the 15-min value
  reacts too late and is what the health check uses.
- ncpu from `nproc`. Log the numbers with the decision
  ("waiting for CPU: 3.4 > 3.0").
- Same hysteresis as memory: a running worker is never
  stopped by this gate.
- The limit 1.5 is below the health check's 2.0, so the gate
  acts before `cpu-load` fails.
- Workers' own tests are reduced by `run-local-tests`
  (nice 10 and one runner at a time).
- The gate itself is a separate card (phase C).
