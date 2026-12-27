# 0088: claude6 on VPS2: two workers and a crash-recovery test (#831, from #828)
<!-- Index: 0088: claude6 on VPS2, two workers and a crash-recovery test (#831) || proposed -->

Status: proposed (2026-12-27: no two-worker result is recorded on main; no howto or lesson names a claude6 crash-recovery run on this host, so it stays proposed, #3441).

## Context
VPS2 runs one worker (claude5). The plan capped it at one because of RAM (955 MB; a second worker was judged to need 2 GB). The user (#828): "I'm ok with 2 workers crashing each other. I want to test recovery procedures ... build monitoring tools and recovery procedures for all vpses."

## Options
1. Stay at one worker until VPS2 has 2 GB. Safe, but no recovery test and one less worker.
2. Add claude6 now (roster MAXCONC 2 on VPS2) and treat OOM kills as the planned test: watch, record, recover.
3. Resize VPS2 first. Costs money; a user decision, not asked for.

## Choice
Option 2, as a time-boxed test with monitoring first.

## Why
- The user accepted the crash risk and asked for exactly this test.
- The router already handles exit 137 (OOM) as "retry later", so a crash costs a retry, not lost work (WIP save, #630).
- Monitoring of CPU, RAM and disk (#827) gives the evidence; watch-verify (#825) catches the crash moment.

## Undo
Set VPS2 MAXCONC back to 1 in the roster and stop claude6 (`worker-ctl stop`). User removal needs a gsu run.

## Limits
Adding the `claude6` account on VPS2 is a root change: it goes through a deploy/gsu approval. Recovery steps found in the test go into a how-to (wiki/howto/), not this record.
