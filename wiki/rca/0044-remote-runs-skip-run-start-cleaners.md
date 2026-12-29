# 0044: remote runs skip the run-start cleaners, so a worker host ran out of inodes
<!-- Index: RCA 0044: remote runs skip the run-start cleaners (inodes full) || worker-launch HEAD is cd only; alarms read blocks, not inodes -->

Found: 2026-12-29 about 07:00 CST, by the manager, card #4090, from worker flags on #4072 and #4079 (claude6: `git worktree add` failed with "No space left on device"). Stopgap: the manager answered the flag on #4079 with self-cleanup steps (each worker owns its trees, mode 700, so the manager cannot remove them) and pinned claude6 to #4079 (`tools/pin-worker`). Its header says pins are set on the user's word (#3384); this one was a manager call for an emergency stopgap, cleared after the run.

## Symptom
- The second worker host's `/` (ext4) had 2838 of 1245184 inodes free (100% used) while bytes were at 63% (12G of 19G). `df -h` looked healthy.
- claude6 idle from 06:52: every run failed at `git worktree add`. The main checkout also held uncommitted changes from #4003, which the park step would have stashed.
- claude6 held 134 `.wt*`/`.c*` worktree dirs (dated 12-17 to 12-29), claude5 20. The repo has 7251 tracked files, so 154 trees use about 1.12M inodes.
- `/tmp` (on `/`): claude5 2693 entries (2321 older than 2 days), claude6 3288 (2794 older than 2 days).

## Cause chain
1. Why full? About 154 old worktrees plus about 5100 stale `/tmp` entries. An ext4 inode count is fixed when the filesystem is made, so the files ran out before the bytes did.
2. Why were they never removed? `modules/system/maintenance/clean-own-tmp.sh` removes a user's own `/tmp` entries and clean, idle worktrees older than 2 days. It has two callers: the local run script in `tools/route-start` (around line 398, #1986), and the cleanups clock job, which runs as the claude user on the manager host only (#2545, decision 0167).
3. Why does a remote run skip it? Remote runs start through `modules/remote-workers/worker-launch`, whose run head is only `HEAD = "cd ~/claude-setup-public && "` (worker-launch:56). None of route-start's run-start steps run there: park step (#2647), heal-user-manager (#2287), install-worker-user-units (#1202), clean-own-tmp (#1986), scratch-gzip (#2449), silent-watch (#1412).
4. Why did the gap open? worker-launch's head dates from 197336e75 (2026-12-16, #814). The cleaner moved into route-start on 2026-12-21 (b707067ee), heal-user-manager on 2026-12-22 (970957ae6). [Lesson 1986](../lessons/1986-fold-needs-every-user.md) said "the others run the script at run start", and that was built for every user on one host, not for every host. Each later step was added to route-start only; the two launchers keep two separate head strings and no test compares them.
5. Why did no alarm fire? `host_stats()` in worker-launch (:422, :454) computes disk % from statvfs blocks (`f_bavail`) only, and `tools/worker-alarm` `disk_alarms` (:1031) fires at 90% of that number. The host showed 63%. The local `check-disk-usage.py` has no inode check either.

## Why the system let it happen
The same class as [lesson 4011](../lessons/4011-pass-settings-to-remote-runs.md) (a local run setting never reached remote runs) and [lesson 3991](../lessons/3991-parity-list-before-cutover.md) (parity list): two launchers that must do the same things, written as two strings. Each fix closed one feature (`--effort`) instead of the design. Disk health counted one budget (bytes) of two.

## Options (research, rule 7)
- O1. worker-launch's head runs one shared repo script (e.g. `tools/run-start-prep`, fetched from origin/main like route-start's `om` helper), and route-start calls the same script. Parity holds by construction; new steps ship by git. The root-installed worker-launch needs one gsu deploy for the change; until then the stopgap and O4 cover it.
- O2. Copy route-start's steps into worker-launch's head. Rejected: it is the two-strings design that caused this.
- O3. A remote per-user timer for clean-own-tmp. Rejected: decision 0167 folded timers away, and install-worker-user-units does not run remotely either.
- O4. A parity test: every run-start step in route-start is in the shared script, or named on an allowlist with a reason (until O1 lands, it fails and names the gap).
- O5. Inodes as a second budget: `host_stats` reports `inodes` % (`f_files`, `f_ffree`), the DISK alarm uses the higher of blocks and inodes, and local `check-disk-usage.py` checks inodes too.
- O6. A worker removes its own worktree when its run ends or its PR merges. Useful, but the cleaner already exists; O1 is the smaller change.

Community and prior art (not official docs):
- Monitor inodes as their own budget; alert on free/total inodes per filesystem (ext4/xfs report it). Red Hat's OpenShift guidance warns at 5% free inodes and goes critical at 3%; OceanBase alarms at 80% used. Kubernetes' kubelet watches inodes but only acts near eviction.
- Reddit r/sysadmin (through the quarantined reader): baseline health checks should include `df -i`, because the inode count is fixed at mkfs and an inode-full disk shows free space in `df -h`. No thresholds given. Stack Overflow and Server Fault: not checked (the fetch tools cannot reach them).

Existing projects (web search "git worktree cleanup stale github"): stalewood (merged = HEAD is an ancestor of the base branch, hook mode), git-workty (`clean --stale N --dry-run`), gwtree, and the Trail of Bits git-cleanup skill. None fits the router, and the repo already has clean-own-tmp, so the fix makes it run, not a new cleaner.

## Choice
1. O1 + O4, one card: a shared run-start prep script used by both launchers, with the parity test.
2. O5, one card: inode % in host_stats, the worker alarm and the local disk check.
3. O6 not now; revisit if trees pile up between runs.

## Fix
None in this page. Each fix is a card, and its PR names this RCA.

## Prevention
- The parity test (O4) fails when a launcher gains a run-start step the other lacks.
- Rule: when the same local-vs-remote gap shows up twice, fix the design (one shared script), not the feature ([lesson 4090](../lessons/4090-one-prep-script-for-every-launcher.md)).

Evidence (manager-only): `df -i /` and `df -h /` through the read-only account on the second host; `worker-ctl runs claude6` and `result claude6 4079`.

Sources:
- https://oneuptime.com/blog/post/2026-07-31-monitor-inode-exhaustion/view
- https://access.redhat.com/node/7126255
- https://en.oceanbase.com/docs/common-ocp-10000000001188029
- https://www.cncf.io/blog/2026/10/05/kubelet-watches-inodes-just-not-until-its-an-emergency/
- https://reddit.com/r/sysadmin/comments/1vbfdiw/what_should_a_basic_linux_server_health_check/
- https://reddit.com/r/sysadmin/comments/ct3fk7/linux_debian_8_no_space_left_on_device_but_the/
- https://github.com/retif/stalewood
