# Plan: self-reliant operations
<!-- Index: Plan: self-reliant operations || 8 phases so the office keeps itself alive without the user (#3881, part of #1728) -->

Status: planned 2026-12-28 (card #3881, part of #1728). Linked from part 6.15 of wiki/plans/rebuild-master-plan.md.

## Goal

Every running part has one owner for each duty (detect, restart, escalate), and the office recovers from any single failure with no user step.

## Rules

1. No step pushes, pings or asks the user. Nothing here ends in "alert the user".
2. A step that needs gsu or a secret may wait in Pending approval. Nothing that keeps the office alive depends on one.
3. Research (rule 7) comes before each choice between options.
4. Each phase is one or more cards, one reviewable PR each. A phase starts when the one before it is merged, except phase 6, which is urgent and may start at once.

## Phases

### Phase 1: as-is chart
- Files: wiki/howto/agent-org-chart.md
- Done when: the chart is built from code only, one entry per running part: what it does, what starts, restarts and watches it, where its alerts go, what happens when it fails; each fact has a file:line.

### Phase 2: one manifest per part
- Files: a manifest next to each part's code; a generator script; its test
- Done when: the generator builds the chart from the manifests, and a test fails for a running part that has no manifest.

### Phase 3: gap list
- Files: wiki/howto/agent-org-chart.md (gap section); one card per gap
- Done when: the gap list comes from the chart, one card per gap, biggest risk first.

### Phase 4: the ideal chart
- Files: wiki/decisions/ (new record, number from tools/next-wiki-number); this page
- Done when: the ideal chart, the steps to reach it and a decision record of one owner per duty (detect, restart, escalate) are merged, after rule 7 research on supervision trees, systemd Restart= with StartLimitBurst, RuntimeWatchdogSec and who watches the watchdog.

### Phase 5: shared library and restart helper
- Files: one health-signal library and one restart helper (paths set by the phase 4 record); their tests
- Done when: parts use the one health-signal library and the one restart helper, and the old copies are deleted.

### Phase 6: manager gap fixes (urgent)
- Files: start-claude-work.sh; claude-work.timer; the watchdog script
- Done when: the lock wait of 120 s, the restarts at +20 s and +90 s, the claude-work.timer period of 1 min and the watchdog that starts a manager down for 3 min are each fixed or recorded as intended, with a test for each.

### Phase 7: one alias
- Files: the shell alias file under modules/claude; its test
- Done when: one alias attaches to the work session or starts it properly, and a test shows both paths.

### Phase 8: failure drills
- Files: one drill script per part; tests/ entry for the drill list
- Done when: each part has a drill that kills or breaks it and shows it recovers with no user step.
