# 0054: a key held by an open PR was alerted as dropped when the split log read failed
<!-- Index: RCA 0054: held key alerted as dropped || the #3979 exemption fails open when its journal read fails (part of #1728) -->

Found: 2026-12-29, manager, from secretary alert items 8782 and 8783. Part of #1728.

## Symptom
At 12:00:37 CST on 2026-12-29 the planner feed raised 2 "Dropped delegate key" alerts in the same second (dl-dac19dfa, dl-251ace3d, "posted 2x, no card"). Both keys were held by open PRs. The router had logged "overlap with an open PR, skipped" for them at 06:27, 07:37 and 10:50 (PR 3603 and PR 3583, both still open). The #3979 rule should have kept both out. Cost: 2 alerts with nothing to do, and about 25 minutes of manager time to find that out.

## Cause chain
1. Why the alert? src_delegate (modules/runner/collect-planner-feeds) drops a key that was posted 2+ times with no card, unless split_prs() names it with an open PR (#3979).
2. Why was it not named? Both keys were missed in the same run, so split_prs() most likely returned {} for that run (my reading: the run's stderr is lost, see 5). Run on the journal of 12:45, the same regex finds both keys.
3. Why would the read fail? split_prs() reads the whole user journal for 48 h (23.7 MB; 1.1-1.9 s on a quiet host) with a 5 s cap (UNITLOG_S), inside the collector's 50 s run cap (DEADLINE_S). At 11:59-12:00 the host was under load: the disk snapshot job "took 147 s", and memory-pressure logged "swapin +85521".
4. Why does a failed read alert? The rule fails open by design: "No log or a failed call: {} (the old rule applies)". The old rule drops the key and alerts.
5. Why no trace? The failure prints "splitlog: skipped (...)" to stderr, and start-planner-run's run() captures a child's stderr and drops it when the child exits 0.

## Why nothing caught it
- The #3979 test covers an open and a merged PR (tests/runner/test_collect_planner_feeds.py:278), not a failed or slow read; the other tests set the read to `true` (no output).
- The router publishes the overlap fact only as a free-text log line; the reader greps 48 h of the whole user journal for it.
- Collector warnings go nowhere, so a slow or failed read is invisible.

## Research
- Grafana alerting: on a query error a rule can "Keep Last State", which helps "mitigate temporary data source issues, preventing alerts from unintentionally firing"; by default an error raises its own DatasourceError alert, not the rule's alert. https://grafana.com/docs/grafana/latest/alerting/fundamentals/alert-rule-evaluation/nodata-and-error-states/
- Write structured, queryable records instead of grepping free-text logs: one JSON record per event, read directly. https://kenrollins.github.io/gemma-forge/journal/journey/12.5-structured-run-logger/
- Community opinion, Reddit r/sre (thin, 2 threads, other context): "Tools that accept unknown keys should fail closed." https://reddit.com/r/sre/comments/1yr1px2/silent_config_schema_drift_after_majorversion/
- Measured here: a filtered read (journalctl -g) takes 1.0-1.2 s, no faster than the full read.

## Options
- A. The router writes each overlap skip to a state file (key, PR numbers, time), and the collector reads that file, not the journal (chosen).
- B. Fail closed: when the overlap source cannot be read, hold every 2x key for that run (no drop, no alert). After 3 failed runs in a row, raise one alert that names the unreadable source, like Grafana's DatasourceError (chosen).
- C. A larger cap or a 24 h window: cheaper, but still a free-text grep and still fails open.
- D. journalctl -g: measured, no faster.
- E. start-planner-run passes the collector's stderr to the journal even on exit 0 (chosen: the next failure leaves a trace).

## Fix
Delegated as a worker card (part of #1728): A, B and E, each with a test that fails without it (tools/run-mutation).
