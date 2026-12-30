# RCA: route-act now's sync-now died with the router's unit (#4251)
<!-- Index: RCA: sync-now died with the router unit || #4251, part of #1728 -->
Topics: deploy-and-services

## Symptom
Card #4251 (router logs, 2026-12-30): the router stopped claude6's run "card closed, moved or unlabelled -> stop, free" 9 times since 00:06 CST, each 10-12 min after a start, on open cards (#4221, #4222, #4239, #1199). Fleet: 29 such stops on 12-30, 39 on 12-29. route-act-sync.log had no write since 00:58 CST though 8 now acts ran after. A sync-now by hand took 51 s.

## Cause chain (5 whys)
1. Runs were stopped. Why: the stop rule in tools/route-cards-to-workers stops a route whose card is not in Now after GRACE_S=600 (the 10-12 min).
2. The card never reached Now. Why: the only way in is `route-act now`, which starts `board sync-now` in the background with `setsid flock ... &` and returns.
3. That sync never ran to the end (no log line). Why: route-act runs inside the router's transient unit (claude-route-now, the flow action). When the unit's main process exits, systemd kills every process left in its control group (systemd.kill(5), KillMode=control-group is the default). setsid makes a new session, not a new cgroup.
4. Proof: tests/test_route_act_sync_survives_unit.sh case 4 runs the old path (ROUTE_NO_SYSTEMD_RUN=1) in a simulated unit and kills the unit's leftovers: the sync never writes. The router already knew this for its own launches: launch_detached in tools/route-cards-to-workers (#2513) says "setsid does not leave the cgroup" and uses systemd-run. The live kill itself is inferred from the empty log, not traced on the host.
5. Why nothing caught it: the route-act tests run outside any unit, where `&` works. The fix in #1555 (go detached so the router does not wait 64 s) was correct outside a unit; lesson 1654 was not applied to this second launcher.

## Fix
- tools/route-act now: inside a unit (INVOCATION_ID set) start sync-now with `systemd-run --user --collect --no-block` in its own transient unit (unique name per call), keeping the flock queue and the log. No unit, or systemd-run fails: the old setsid path.
- Test: tests/test_route_act_sync_survives_unit.sh (fake board, fake systemd-run, a "unit" killed at its end).

## The 20 s cap in write-task-line-from-transcript.py
`resync` (line ~95) runs sync-now in a hook with a 20 s timeout (#1633: a hook must not block). With a 51 s sync it times out. Not changed here: it only fires when the task line's card sits in Queued, it is not in a unit that ends (the session lives on), and the router's now act is the main path. Follow-up: start it through the same detached launcher instead of waiting 20 s.

## Done check
router-decisions shows no moved-stop on a card still open and routed for 24 h after deploy.
