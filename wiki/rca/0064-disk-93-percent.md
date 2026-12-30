# 0064: root stayed at 93 percent after the disk alarms
<!-- Index: RCA 0064: disk at 93 percent || nothing capped the biggest growers (transcripts, journal, dated sudo.log); alarms only report; root caps in #4149 -->

Found: 2026-12-29, planner draft dl-e992fd9e, card #4149 (part of #1728; follow-up to #4138 and part 1, PR 3734). The user wrote: "Ok but disk is still at 93%". Related: RCA 0045 (alarm quiet while critical).

## Symptom
Root (/) at 93 percent on 2026-12-29. The numbers below come from the measurement evidence files on the card (workers cannot read the manager's home; not re-measured here):
- ~/.claude/projects: 2.5 GB, of which 1472 MB is files older than 2 days (cleanupPeriodDays not set, so Claude Code keeps transcripts for its default period).
- containers: 1.2 GB, of which claude-browser:latest is 909 MB.
- systemd journal: 1021 MB.
- /var/log: the dated copies of sudo.log from 12-16 and 12-17 were uncompressed when measured; on 2026-12-29 they are compressed (sudo.log-20261216.gz, sudo.log-20261217.gz), so no uncompressed dated copy is left.

## Cause chain
1. Why 93 percent? Four growers had no cap: transcripts, the container image store, the journal, the dated sudo.log copies.
2. Why uncapped? Each was owned by someone else's default: Claude Code (retention), podman (images stay until pruned), journald (SystemMaxUse unset, so the default is 10 percent of the filesystem, up to 4 GB), logrotate (see 3).
3. Why were the sudo.log copies never rotated? The stock config has dateext; two rotations on one day failed, and the files left behind (sudo.log-20261216, sudo.log-20261217) matched no stanza. Fixed for new rotations by the dateformat (-%Y%m%d-%s) plus compress in #1088; the two leftovers are compressed now (.gz), so no extra stanza is needed.
4. Why did the root-owned ones wait? The journal and /var/log are root-owned; every change needs a gsu run with a sudo plan, which waits in Pending approval. The user-side cap (part 1) could ship without it.
5. Why did the alarms not end it? #4075 and #4099 (and RCA 0045's re-post) tell a person the disk is critical. None frees a byte, and the person's fix needs root. An alarm is a report, a cap is a control: the system had reports for a full disk and no controls on the growers.

## Why nothing caught it
Tests covered each alarm path. No test or check said "each big grower has a cap": a new grower, or an old grower whose cap silently failed, shows up only as a higher percentage.

## Options (rule 7)
- A. Cap each grower at its source (chosen): journald SystemMaxUse, a logrotate stanza for the dated copies, cleanupPeriodDays for transcripts (part 1).
- B. A cleanup job that deletes the biggest old files when use passes a line. Works for anything, but deletes by guess and runs as root; it hides which grower is the problem.
- C. A bigger disk. Not a worker or repo decision; does not remove the uncapped growth.
Reddit: asked via broker (no Reddit access here). Community opinion not yet read. Docs: journald.conf(5) SystemMaxUse; logrotate(8) size, compress, nodateext.

## Choice
A. Root part in #4149: modules/system/maintenance/setup-disk-root-caps.sh, run once as a pinned gsu step (wiki/queue/4149.steps): drop-in /etc/systemd/journald.conf.d/50-size.conf with SystemMaxUse=300M, restart systemd-journald, journalctl --rotate, then journalctl --vacuum-size=200M (restart first, so the new cap applies; rotate first, because the man page says vacuum only operates on archived journal files while --disk-usage includes active ones; vacuum to 200M, below the 300M cap, because --disk-usage adds the active files to what is left). The script's own check fails if the journal is not under 300M. The dated sudo.log stanza was dropped in review: the copies are compressed already. Containers (909 MB image) are not part of this card: a prune needs its own decision on which image to keep.

## Expected result and test
After the gsu run, df shows / under 70 percent only if part 1 also ran; the card's last check is a kept run with df. tests/test_disk_root_caps.sh runs the script in a fake root; a mutation that drops SystemMaxUse fails 4 of its checks. Remaining gap: no standing check that every big directory has a cap (a later card).
