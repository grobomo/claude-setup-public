# RCA 0237: router quiet shown in the app, not reported by the watchdog
<!-- Index: RCA 0237: router quiet unreported (#4989) || watchdog alarmed on causes, not the symptom -->

Card #4989 (delegate dl-18450967, part of #4834).

## Symptom
2027-01-01 ~16:58 CST the user saw "router quiet since 16:46" on the worker rows of the app: no router tick for about 12 min (threshold 10 min). No watchdog alarm reached the manager first; the user reported it.

## 5 whys
1. Why did nobody report it? The office watchdog (check-office.py) had no rule for it.
2. Why no rule? It never read router-history.jsonl; the app's idle_reasons() was the only reader.
3. Why only the app? The check lived inside serve-comms-app.py, so a second reader would copy the threshold (lesson 1116).
4. Why did the cause alarm not cover it? The watchdog alarmed on causes (GitHub limit items), and the manager had deferred that cause alarm; nothing watched the outcome.
5. Why did the system allow that? No rule said "every symptom the app shows has a watchdog alarm". SRE practice: alert on symptoms, keep causes for diagnosis (https://sre.google/sre-book/monitoring-distributed-systems/).

## Fix (this PR, #4989 part 1)
- modules/comms-app/worker_status.py: one reader (last workers row) and one threshold (QUIET_S = 600) for the app and the watchdog.
- check-office.py router_checks(): alarm "router:ROUTER QUIET" with the app's exact text and the last router-last.txt line as the likely cause. The key has no time or count (lesson 1179). The existing streak and escalation path carries it to the manager.
- tests/test_watchdog_router_quiet.py: replay of 16:43-16:46 rows raises it at 16:58, not at 16:56.

## Split out (filed follow-up cards)
Card #4989 is narrowed to the shared reader, ROUTER QUIET and this RCA. The rest is filed:
- ALL IDLE WITH WORK: dl-f477c566
- WORKER ERROR 3-tick streak: dl-36352846
- REMOTE STALE: dl-fa5ef5cb
- pain card after 30 min open: dl-3bdd8dab
- rule 7 threshold research: dl-424ccd4c

## System that prevents it
Enforced by: tests/test_watchdog_router_quiet.py (the app and the watchdog must give the same text for the same row; removing the rule from the tick fails it) and the split cards above for the other symptoms
Proof signal: router gaps over 10 min the user reports before the watchdog: 0 per week
Check: python3 -I tests/test_watchdog_router_quiet.py
