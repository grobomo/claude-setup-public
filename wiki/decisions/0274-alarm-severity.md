# 0274: Alarm severity uses the pain levels 1-4
<!-- Index: Alarm severity uses pain levels 1-4, one line format (#3986) -->
Topics: board-and-github wiki-and-docs

Status: accepted (#3986, part of #1728).

## Context

Alarms come from many sources with different words and no severity. The pain system already has levels 1-4 and the master-log rules file maps alarm kinds to them.

## Options

1. A new alarm scale (info/warn/crit). A second scale to keep in sync.
2. Reuse pain levels 1-4 per alarm name (chosen).
3. Two levels only (Grafana thread). Too coarse: hardware vs router dead vs old PR.

## Choice

Option 2. Each alarm name gets one level in `modules/pain/master-log-rules/alarms.json`; hardware and auth are 4, above LOW-SUPPLY (2). One line format: `SEV NAME owner: first step`. Full table and PR list: [alarm-severity plan](../plans/alarm-severity.md).

## Why

No second scale; levels already drive cards (3 -> P2, 4 -> P0/P1); community practice is 4-5 levels with a separate cleared state (links in the plan, opinion only). Levels 3-4 stay rule-only. Cheap to change: one rules file.
