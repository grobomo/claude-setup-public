# Check the manager-off acceptance (#1681)
<!-- Index: Check manager-off acceptance || tools/check-manager-off-acceptance, P0 #1420 -->

Plan pipeline-rebuild-1420 ends with: flag manager-off 4 h, then every flow-line target met for 4 h, then 24 h.

1. `tools/manager-off 240` (max 240 min; re-arm before it ends).
2. After the window: `tools/check-manager-off-acceptance --hours 4` (later `--hours 24`).
3. Each line is `metric: met | missed | no data`, then `flag: on all window` or `flag: LAPSED`. Exit 0 only if no metric missed and the flag covered the window.

Rules: targets come from `ALARMS` in tools/flow-line (read only). One bad row in the window = missed. A null metric in every row = no data, never a miss.

Flag history: manager-off keeps none, so the check reads the current flag file plus `START END` (epoch seconds) lines in `manager-off.log` next to flow.jsonl. For 24 h, append the old flag's span before re-arming. Gaps over 120 s count as lapsed. Nothing writes that log yet (open item).
