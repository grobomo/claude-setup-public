# RCA: local workers idle about 713 min a day behind the load gate
<!-- Index: RCA: host-busy load gate idles local workers || #4848, part of #1728 -->
Topics: workers

## Symptom
claude2, claude3 and claude4 lost about 713 min in 24 h (321, 214, 178) to "local busy: load high". host_busy() in tools/route-cards-to-workers blocks a local start when the 1-min load is over 4 x CPUs = 8.

## Sample (this host, 2 CPUs, one worker run, 2027-01-02)
- loadavg 6.7 / 15.5 / 17.3; vmstat 5 s: us 62-67, sy 31-38, wa 1, run queue 8-13, so CPU saturation, not IO wait.
- PSI cpu some avg60 58, avg300 69; io some avg60 13.5.
- Swap 452 of 512 MB used, si/so 1000-3000 pages/s in bursts (memory PSI some avg60 5, so swap is a side effect, not the main cause).
- Top CPU: claude -p review runs, write-pain-readings, gh pr list and gh api graphql polls, collect-planner-feeds, clean-claude-scratch. Almost all are background pollers and reviewers, not worker runs.

## Why (5 whys)
1. Why were workers idle? host_busy() returned load high on most ticks.
2. Why was load high? Background jobs (pollers, planner feeds, auto reviews) keep both CPUs saturated by themselves.
3. Why did that idle workers? The gate counts all load, and with zero worker runs going, holding the next worker back cannot lower it.
4. Why does nothing clear it? The load never falls below 8 while the pollers run, so the gate stays shut and no worker ever starts.
5. Why was it not seen? The gate was tuned (#373, #797) for piled-up worker runs; measure-worker-busy shows the loss but nothing tied it to the gate.

## Why the system let it happen
One threshold judged every cause of load the same, and nothing limited the gate's damage when the load was not the workers'.

## Options (rule 7: Reddit not reachable by me; community check asked via the PR)
1. Floor: the gate never blocks the last idle local worker (load only; low memory still blocks). Smallest; chosen now.
2. Gate on PSI cpu some instead of load (decision 0352 plans this). Better signal, needs a threshold from data.
3. Cut the background CPU (poll intervals, gh calls). The real long-term fix; a separate card per poller.
4. Move one local worker remote: costs a host, no code.

## Fix
host_busy(floor=True) when no local run is going: only low memory blocks. tests/test_host_busy_fix.sh. Expect at least one local worker always busy.

## Not fixed
The pollers' own CPU (option 3) and a PSI gate (option 2). Measure after 24 h with tools/measure-worker-busy.

## System that prevents it
Enforced by: tests/test_host_busy_fix.sh
Proof signal: host-busy minutes per local worker per 24 h (tools/measure-worker-busy): under 120
Check: bash tests/test_host_busy_fix.sh
