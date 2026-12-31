# RCA: planner supply is below delegate inflow (dl-aa70087f)
<!-- Index: RCA: planner supply below delegate inflow || dl-aa70087f, part of #1728 -->
Topics: workers

## Symptom
In 24 h (card dl-aa70087f, part of #1728): 159 delegates were filed; 32 planner ticks posted 41 keys and 55 ticks posted nothing. Draft time p50 886 s, max 1419 s. The last 4 ticks each asked for 2 items. 292 delegates were open (oldest 5798 min) while claude5 spent 783 min in p0-standby / none-startable and the fleet was 40 percent busy.

## Five whys
1. Why does inflow beat outflow? Every key reaches the board only through one LLM draft per tick (modules/runner/start-planner-run, `_tick`), at most 96 ticks a day, and a draft posts 1-2 items. 41 out against 159 in.
2. Why does a tick post only 2 items? `_fit_cap` fits draft_s = fixed + per_item * n and caps the ask at (0.7 * 1500 - fixed) / per_item. With a fixed part near 700 s (reading the feed and repo is paid once per draft) the cap is 2 (#4039, dl-ae470ce3).
3. Why is each draft that expensive? The planner re-reads and re-plans every item, even a delegate the manager already wrote as a full spec ("Plan: ... Step 1 ... Files ... Done when"). That work is done twice.
4. Why are standby workers idle while 292 delegates wait? p0_step hands a worker a free key, but a key becomes a card only after a planner post, so worker capacity cannot help the bottleneck.
5. Why did no alarm fire? No check compares delegates filed per day with keys posted per day; the alarms watch single ticks (timeouts, refusals, retired keys), each of which looked healthy.

## Why the system let it happen
The ask cap (#4039) was built to stop timeouts and did; nobody measured throughput against inflow. The alarm part belongs to tools/worker-alarm, which is out of scope here (open #4379).

## Fix
Decision 0310: a full-spec delegate becomes an item with no draft. Replay: tests/runner/test_planner_supply_replay.py.
