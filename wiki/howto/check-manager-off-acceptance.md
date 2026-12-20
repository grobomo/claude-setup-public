# Check the manager-off acceptance (#1681)
<!-- Index: Check manager-off acceptance || tools/check-manager-off-acceptance, P0 #1420 -->

Plan pipeline-rebuild-1420 ends with: flag manager-off 4 h, then every flow-line target met for 4 h, then 24 h.

1. `tools/manager-off 240` (max 240 min; re-arm before it ends).
2. After the window: `tools/check-manager-off-acceptance --hours 4` (later `--hours 24`).
3. Each line is `metric: met | missed | no data`, then `flag: on all window` or `flag: LAPSED`. Exit 0 only if no metric missed, no metric has no data, and the flag covered the window.

Rules: targets come from `ALARMS` in tools/flow-line (read only). One bad row in the window = missed. A null metric in every row = no data: not a miss, but it fails the check (an unmeasured target is not met, #1722). To accept one, add `--allow-no-data NAME` (NAME = the alarm key, e.g. `ci_min`; repeatable); its line then reads `NAME: no data (exempt)`.

Flag history: the check reads the current flag file plus `START END` (epoch seconds) lines in `manager-off.log` next to flow.jsonl. Gaps over 120 s count as lapsed. tools/manager-off writes it (#1714): when a flag span ends (`--clear`, a re-arm, or any call that finds the flag expired) it appends one `START END` line (START = flag mtime, END = now, or the flag end if that came first). It renames the flag away first, so a span is logged once. Re-arming no longer needs a manual append.
