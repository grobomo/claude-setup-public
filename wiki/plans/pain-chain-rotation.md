# Plan: chattr +a and sealed-segment rotation of the pain chain (#3191)
<!-- Index: Pain chain rotation plan (#3191) || phase 6 sub-plan of pain-outside-scorer: R4 chattr +a, sealed segments, cards -->
Topics: security deploy-and-services workers

Status: planned. Part of #1728, phase 6 of wiki/plans/pain-outside-scorer.md (decision 0222). No code and no sudo in this card. Every root step is for the user to approve (decision 0069); none is run here.

## How I read the card
Phase 6 says: R4 `chattr +a` after the VPS copy works, and rotate by sealed segments. The parent plan says the file is chain.jsonl; the code (modules/pain/scorer/tick.py) writes `chain.log`. This plan uses chain.log names and fixes the parent plan's name in card C6.

## Why rotation needs a design
- `chattr +a` (chattr(1), attribute `a`): the file can only be opened for append; it cannot be truncated, renamed or deleted, even by its owner. Only root (CAP_LINUX_IMMUTABLE) can clear it.
- So the scorer can never rename a full chain.log to "seal" it. A rename is exactly what +a forbids.
- Fix: never rename. A segment is a file with its own name, and sealing is a root step on a file that stays where it is.

## Design
1. Files: /var/lib/pain-scorer/chain-0001.log, chain-0002.log, ... The highest number is the active segment. (Today's plain chain.log becomes chain-0001.log in card C1; the lines are unchanged, so every hash stays valid.)
2. Hash continuity: the first line of segment N+1 has `prev` = hash of the last line of segment N, exactly like any other line (pain_chain.append already does `prev = _hash(last line)`). Its `data` carries `{"seq": K+1, "segment": N+1, "sealed": "chain-000N.log", "sealed_lines": K}`. So the chain is one chain cut into files, and an edit in a sealed file breaks the next segment's first prev.
3. When to rotate: tick.py rotates when the active file has 10000 lines (the timer is hourly (pain-scorer.timer), so 10000 lines is about 14 months; the number is a card C1 setting). Rotation is rare, so a root step per segment is acceptable.
4. Rotation sequence (scorer side, no root): the tick sees the active file is full, creates the next file (O_CREAT|O_EXCL, mode 0640, the dir is owned by pain-scorer), writes the first line, then continues there. It never touches the full file.
5. Seal (root, per segment): `chattr +a` on the new file right after its first line exists (R4b), and `chattr +i` on the full file (R4c, immutable: not even appends). Until R4b runs, the new segment is protected only by the VPS copy; the tick raises `chain-unsealed` (a line in the tick output, picked up by the pain sensor) if the active file lacks +a (`lsattr`) for more than 2 days.
6. Directory: R4a sets `chattr +a` on /var/lib/pain-scorer itself once. With +a on a directory, files can be created but not renamed or deleted. This closes the "delete the file and start over" hole (a new chain would not match the VPS head anyway, but the delete itself is blocked). Check that the scorer still can create files in it and that the tmpfiles/systemd-tmpfiles clean does not try to remove files there (the tmpfiles line has no age field, so it does not).

## What follows a segment boundary
- pain_chain.py: `verify(path, start=GENESIS)` takes the expected first prev; `append` finds the active segment and the last line across files (reads the newest file; if it is empty, the last line of the one before). `seq` today is `len(lines)+1` in tick.py; it must come from the last line's data (seq + 1), not from a line count, or it restarts at 1 in the new file.
- tools/verify-pain-chain: takes a directory (or a list of files in order), checks each segment against the last hash of the one before, prints "chain broken at segment N line L". A single file argument keeps working (exit codes unchanged: 0 ok, 1 broken, 2 usage).
- modules/pain/scorer/check-chain-fresh and compare-chain-counts: today they read one COPY and require seq from 1. They must read the newest segment of the copy and accept the first seq of a segment as the previous seq + 1 (not 1).
- VPS copy (receive-chain-line): the copy is one file plus COPY.heads. It does not need segments (the VPS can keep one growing file). It already refuses a line whose prev is not its head, and the segment's first line is a normal line, so the push works unchanged. The sealed-line fields are just data. The VPS check that a push after rotation was accepted is the proof (card C5).
- The report reader and rewards publisher (--rewards) read only the latest data, so they are unchanged.
- Resync after a lost local file: copy the VPS file back and split it into segments at the lines whose data has "segment" (a small tool in C4), never restart from genesis.

## Order (after the VPS copy works, phase 5)
1. C1 to C3 (no root, any order after C1): code, tests, verifier.
2. R4a: dir +a. Then R4b on the active segment. Verify, then watch two ticks.
3. C5: first real rotation test on a copy (not live).
4. Live rotation happens when the file is full; then R4b (new file) and R4c (old file).

## Sudo plan (NOT RUN; each step needs the user's approval)
Each step is a pinned .steps file in the usual queue (wiki/plans/279-sudo-audit-install-plan.md; wiki/lessons/2145-pin-what-execstart-loads.md). D=/var/lib/pain-scorer, F=active segment, O=full segment. Commands are fixed, no variables from the repo.

R4a, once, why: stop delete and rename of any file in the dir.
```
chattr +a /var/lib/pain-scorer
lsattr -d /var/lib/pain-scorer
```
Check: the lsattr line shows `a`. As the scorer user (via the next tick): a new file can be created; `rm` and `mv` of a file in D fail with "Operation not permitted".

R4b, per segment, after its first line exists, why: no rewrite or truncate of the live file.
```
chattr +a /var/lib/pain-scorer/F
lsattr /var/lib/pain-scorer/F
```
Check: lsattr shows `a`; the next tick still appends (the line count grows by 1); `verify-pain-chain` says "chain ok"; `truncate -s 0` as the scorer user fails.

R4c, per rotation, why: freeze the full segment (+a still allows appends, so swap it for +i).
```
chattr -a /var/lib/pain-scorer/O
chattr +i /var/lib/pain-scorer/O
lsattr /var/lib/pain-scorer/O
```
Check: lsattr shows `i`, the file hash (sha256sum, run by root) is the same before and after, and the VPS copy head still equals the head hash in the new segment's `prev`. Do R4c only after the new segment's first line is on the VPS.

What leaves the box: nothing. Server-changelog row per step: time, step id, the lsattr output.

## Rollback (chattr -a)
Needed when a tick fails with EPERM or the chain must be repaired.
```
chattr -a /var/lib/pain-scorer/F
chattr -i /var/lib/pain-scorer/O
chattr -a /var/lib/pain-scorer
lsattr -d /var/lib/pain-scorer
```
Check: lsattr shows no `a` or `i`; one tick appends. Never delete or restart the chain to fix it: the VPS checks prev. If a local segment is damaged, compare with the VPS copy first and resync from it (C4). Whole rollback = revert the code cards and run these lines; the data stays valid because the lines are unchanged.

## Phases (one worker card each; each names its files)
1. C1 segment names and seq: modules/pain/scorer/pain_chain.py (active segment, verify with start, seq from last line), modules/pain/scorer/tick.py (use chain-0001.log, rotate at 10000 lines, write the first line), tests under modules/pain/tests/ for rotation, and a mutation that edits a sealed file.
2. C2 verifier: tools/verify-pain-chain, its test in tests/.
3. C3 checks: modules/pain/scorer/check-chain-fresh, modules/pain/scorer/compare-chain-counts, their tests.
4. C4 resync tool: new modules/pain/scorer/split-chain-copy (VPS file to segments), its test and README entry in modules/pain/scorer/README.md.
5. C5 rotation proof on the VPS side: a test that pushes a rotated chain through modules/pain/scorer/receive-chain-line and check-chain-fresh; no new code expected.
6. C6 sensor `chain-unsealed` and the doc fix (chain.jsonl to chain.log): modules/pain/scorer/tick.py (lsattr check, read-only, the scorer may run lsattr on its own dir), wiki/plans/pain-outside-scorer.md.
7. C7 R4a/R4b/R4c as .steps files and an install script: modules/pain/install-pain-chain-seal.sh, its .steps pins; needs approval to run. Inventory rows in wiki/inventory/dependencies.md.

## Risks and open points
- Disk: segments only grow; at 10000 lines the file is a few MB. Archive is not needed within a year.
- An unapproved R4b leaves the live file unsealed (the sensor in C6 says so); the VPS copy still catches a rewrite at the next push.
- Directory +a also stops the scorer from deleting its own temp files in D; publish() writes to /run/pain-rewards, not D, so it is not affected. C1 must not create temp files in D.
- Not checked on the live host (no sudo here): that systemd's ReadWritePaths with `ProtectSystem=strict` allows create in an +a dir. Test it in the R4a step on a scratch dir first (C7).

Sources: chattr(1) and lsattr(1) man pages (attribute a and i); modules/pain/scorer/pain_chain.py, tick.py, receive-chain-line, check-chain-fresh; wiki/plans/pain-outside-scorer.md. Reddit: asked via broker.
