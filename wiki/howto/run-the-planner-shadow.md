# How to give the planner shadow tick its two inputs
<!-- Index: Planner shadow inputs (#2177) || PLANNER_FILED_CMD, PLANNER_WOULD_FILE, visible skip -->
Topics: workers deploy-and-services

Source: #2177 (part of #1728), tick from #2166, code in modules/phase5/planner_inputs.py.

Without these two values the planner tick (modules/phase5/planner_tick.py) measures nothing. Add to `~/.config/claude-vps/phase5-shadow.env` (a manager step; the file is never written by a worker). `R` is the deployed clone:

```
PLANNER_FILED_CMD=R/tools/planner-filed-cards
PLANNER_WOULD_FILE=%h/.local/state/claude-setup/planner-would-file.json
```

1. `PLANNER_FILED_CMD`: prints the cards the OLD planner filed in the last 24 h as JSON `[{"title", "created"}]`. It lists issues with label `P4` (gh GET only) and keeps those whose body starts `Plan: `: the two marks of tools/file-standing-card and refill-backlog-from-plans. A hand-filed card, a P3 card or an `[L4] Plan:` card is left out. Repo: `PLANNER_REPO`, else `REPO` from board.env. Limit: a hand-filed P4 card whose body starts `Plan: ` would count.
2. `PLANNER_WOULD_FILE`: a JSON list of titles, written by `tools/planner-would-file FILE` before each tick. It runs the existing dry runs (refill on a copy of the planner backlog in a temp dir, and file-standing-card without `--apply`): no claude call, no board write, cost 0. This is the deterministic planner path; the paid LLM planner pass is not built, so a cap (#2169) is not needed yet.

Run both before the tick with a drop-in for the tick unit (`systemctl --user edit UNIT`, UNIT = the planner tick unit from #2166):

```
[Service]
ExecStartPre=R/tools/planner-would-file %h/.local/state/claude-setup/planner-would-file.json
ExecStartPre=/usr/bin/python3 -I R/modules/phase5/planner_inputs.py check
```

## A skipped tick is visible

`planner_inputs.py check` does nothing when both values are set. When one is unset it logs `planner tick: no input (...)` and posts one hub journal row per day (key `shadow-planner-skip-YYYYMMDD`, class `invalid`). The gate wants 0 invalid rows over 24 h, so "skipped" cannot read as clean. It needs `HUB_SOCKET` in the same env file.

Check: `journalctl --user -u UNIT` shows `planner tick: N ledger rows` (not "no input"), and `tools/phase5-measure` shows rows for pair builds.
