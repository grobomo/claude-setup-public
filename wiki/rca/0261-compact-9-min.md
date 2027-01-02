# RCA: a fresh manager session auto-compacted 9 min after start (#5383)
<!-- Index: RCA: compaction 9 min after start || firm restart limit ignored the compact window (#5383) -->
Topics: workers testing

Found: 2027-01-02, delegate dl-8be0e745. Part of #1728.

## Symptom
Numbers are from the card (its transcript usage rows), not re-measured here. Session 1404761b started at 35.5k tokens and compacted at about 84k, 9 min in. Session facts showed 6.4 compactions per session-hour.

## 5 whys
1. Why compact at 9 min? The context grew 35k -> 84k fast, so the window was reached early.
2. Why so little room? Start context is 35k (up from 23.4k when decision 0036 was made) and the window is 120k.
3. Why no restart before the compaction? The Stop hook firm restart ask fired at more than 150000 tokens (FIRM_RESTART_TOKENS), above the 120k window, so it could never fire. The other trigger needs 2 compactions already.
4. Why was that not seen? The two numbers lived in two files (settings.json and the hook); 0036 changed one and nothing tied the other to it.
5. Why did nothing catch it? No test compared them.

## Fix (this PR, first part)
The ask limit now defaults to 60% of CLAUDE_CODE_AUTO_COMPACT_WINDOW (72k at 120k), read from the env or settings.json, so it follows the window. FIRM_RESTART_TOKENS still overrides. Test: modules/claude/continuous-work/tests/test_firm_restart_limit.sh.

## Not done (split into follow-up cards)
- Measure each start-context part (session facts, CLAUDE.md files, MEMORY.md, hook output) and cut the biggest.
- Before/after numbers (tokens per reply, compactions per session-hour) and the "3 sessions, 60+ min, 0 compactions" proof need live sessions; a worker cannot produce them.

## System that prevents it
Enforced by: modules/claude/continuous-work/tests/test_firm_restart_limit.sh
Proof signal: compactions per session-hour in session facts: 0
Check: bash modules/claude/continuous-work/tests/test_firm_restart_limit.sh
