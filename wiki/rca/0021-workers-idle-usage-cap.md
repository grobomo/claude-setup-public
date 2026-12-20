# 0021: workers idle for hours at 91% weekly usage
<!-- Index: RCA 0021: workers idle for hours at 91% weekly usage -->

Found: 2026-12-15 ~10:55 CST, by the user (#611 "Only
manager is working"), issue #612. Fix: decision
[0072](../decisions/0072-router-no-usage-cap.md), gate #613.

## Symptom
claude2, claude3 and claude4 did nothing with ~20 cards
queued. The user had to come to the terminal to ask why.

## Timeline (CST, from router-history.jsonl)
- 12-12: router ships with caps 5h 80%, weekly 90%.
- 12-14 17:13 onward: short "limits" spells.
- 12-15 06:34-11:07: all workers "limits" most of the time
  (weekly 91%), short gaps at 08:21 and 10:06.
- 10:55: user opens #611. 11:04: caps off (live config).
  11:07: all three workers busy.

## Cause chain (5 whys)
1. Why idle? The router's `usage_high()` saw weekly 91% >=
   `ROUTE_MAX_7D` 90 and assigned nothing.
2. Why a 90% cap? #239 step 2 kept a reserve for the manager.
   Nobody asked the user whether a reserve was wanted.
3. Why did the manager not act? I saw "limits" in the
   heartbeat and accepted "workers resume after the 19:00
   reset" as normal, instead of asking whether idling with
   quota left served the goal (priority 1: keep workers busy).
4. Why no alarm? The idle alarm treats "limits" as an
   expected state, not as starved workers.
5. Process gap found while fixing: I set my task line to
   "#612" before #612 existed. `tools/doing` never checked
   that the number is a real open issue, so work could run
   with no card to learn from.

## Why tests missed it
The tests checked that the cap works, not whether the cap
was the right policy. Policy is not testable; asking is.

## Why nobody noticed sooner
"limits" looked like a deliberate pause. No alarm for "all
workers paused while quota is left".

## Fix
- Live: `ROUTE_MAX_5H=101`, `ROUTE_MAX_7D=101` in
  claude-wake.env (11:04).
- Code: defaults 101 in tools/route-cards-to-workers (#612).
- Gate: `tools/doing` refuses a #N that is not an open
  issue (`board is-open`, #613, tests 12-15 in
  tests/test_doing.sh).

## Prevention
- No cap by default (0072): the state cannot recur unless
  someone sets a cap on purpose.
- Manager rule: an idle worker with queued cards is never
  "normal"; question every pause reason (lesson 612).
- Gate #613: no work without a real card.
