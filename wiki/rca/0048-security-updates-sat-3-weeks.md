# 0048: security updates sat for 3 weeks with no card
<!-- Index: RCA 0048: security updates sat 3 weeks || the maintenance runner could not run while local workers run; no alarm for pending security notices -->

Found: 2026-12-29, by the planner (draft dl-fddf7a33), card #4087 (part of #1728). Not yet verified against the host's dnf history: the facts below are from the card.

## Symptom
21 security notices were pending (kernel, glibc, grub2, dbus, expat, crun). The running kernel was 264.24, the newest installed or available was 264.29. No card asked for the update for about 3 weeks.

## Cause chain (what the code shows, plus one open question)
1. The only unattended path is `run-maintenance-while-claude-stopped.sh`. Its wait (`claude_running`, matches any process named claude) never ends while local workers claude2-4 run, because they always run. After WAIT_SECS (600) it aborts with "nothing was run". So a run could not succeed, whoever asked for it. Fixed in #4087 (workers are paused first).
2. Nothing turns "security notices pending" into a card. No health check reads `dnf updateinfo list --security`, so the age of the oldest notice was invisible. OPEN: confirm this on the host; if no such check exists, a check that opens a card after N days is the missing alarm (follow-up).
3. Applying updates is a root change that needs a tap. With no card there was no tap to give.

## Fix and prevention
- Done here: the runner pauses workers (STOP-ONE switch), ends their claude after a grace, and resumes them, also on abort. Test: modules/system/maintenance/tests/test_maintenance_pauses_workers.sh.
- Done here: wiki/queue/3998.steps, the update batch behind the user's tap (root free check first).
- Proposed, not installed: decision 0284 (scheduled security-only updates).
- Follow-up: an age alarm on pending security notices (open a card after 7 days).
