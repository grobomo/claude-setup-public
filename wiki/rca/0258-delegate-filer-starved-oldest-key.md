# RCA: the delegate filer carded newest first, so the oldest key starved
<!-- Index: RCA: filer order starved the oldest delegate key, so the pipe read as full || #5263, part of #1728 -->
Topics: workers

## Symptom
Key dl-36d6f6f5 waited 648 min as pending while the filer ran every 5 min. A dry run with --max-adds 20 showed it 9th in line. tools/delegate calls the pipe full when the oldest pending key waits over 60 min, so every new non-user key was held as a draft, the planner refiled it as a newer key, and the oldest key stayed starved.
Source: card #5263 text (evidence 1).

## Cause chain (5 whys)
1. The oldest key was never carded: tools/file-delegate-cards sorted each band newest first and a --clock run adds at most 5.
2. New keys arrive about 5 per run, so the newest 5 always fill the cap and older keys never reach it.
3. The pipe-full check (tools/delegate) reads the oldest pending key, so it stayed on, held new keys as drafts and the refiles made more new keys.
4. Newest first was chosen in #4864 to serve fresh work first; nobody asked what happens when arrivals match the cap.
5. The #4864 test only checked that the newest key goes first and the cap holds.

## Why tests missed it
No test ran several runs with arrivals equal to the cap and asked whether an early key is ever carded.

## Why nobody noticed sooner (missing alarm?)
The Delegate ledger line showed the age, but read as "busy", not "starving".

## Fix
#5263: oldest first within a band (decision 0359). User keys still first; cap and 24 h limit unchanged.

## Prevention
A FIFO order bounds a key's wait by backlog size over the cap.

## System that prevents it
Enforced by: tools/file-delegate-cards (sort key band, t)
Proof signal: oldest pending key age in the Delegate ledger line: target under 60 min
Check: bash tests/test_file_delegate_cards_no_starve.sh
