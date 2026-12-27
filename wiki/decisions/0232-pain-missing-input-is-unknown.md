# 0232: pain sensor with no input yet is unknown, not bad (#3315)
<!-- Index: 0232 Pain missing input is unknown || tools/run-pain-detectors -->

Topics: pain
Status: accepted 2026-12-26 by the manager (#3315).

## Context
Decision 0226 made tools/run-pain-detectors exit 1 on any bad input. Sensors whose input has no producer yet (tool-crash, canary-touched) have no file at all, so every pain pass failed at the detector step. Card MW of #1728.

## Options
1. (a) All listed inputs absent = unknown: print "unknown NAME: no input yet (FILES)", skip the sensor, exit 0 for it.
2. (b) Keep exit 1: the pass stays red forever and hides real failures.
3. (c) Take sensors with no producer out of the sensor dir: the sensors exist and are tested; moving them back later is easy to forget.

## Choice
(a). Stale, future-dated or partly missing input, timeouts and out of time still exit 1.

## Why
Monitoring tools treat "no data" as its own state, not as a failure: Datadog lets a monitor keep its state or show "no data" instead of alerting (https://docs.datadoghq.com/monitors/guide/on_missing_data/); Nagios has UNKNOWN beside CRITICAL (https://www.oreilly.com/library/view/nagios-2nd-edition/9781593271794/ch04s03.html). A producer that fails is still seen: tools/fill-pain-inputs prints a FAIL line and exits 1.

Supersedes only the missing-input part of 0226.
