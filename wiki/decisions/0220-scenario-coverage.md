# 0220 A daily clock job finds a red harness scenario (#3038)
<!-- Index: 0220 Scenario coverage: daily run || accepted -->
Topics: testing deploy-and-services

Status: accepted 2026-12-25. Part of #1728.

## Context
CI runs a scenario of `tests/harness/scenarios/` only when its own folder changes. A change to a tool or module a scenario runs does not run it, so three of 83 scenarios (80 pass, 3 fail) went red on main and nobody saw it.

## Options
- (a) Map each scenario to the tool and module paths it runs, and add those paths to the CI trigger. Exact, but the map must be kept by hand, goes stale silently (the very failure we have), and a scenario that runs many modules re-runs on most PRs.
- (b) A daily clock job that runs `tests/harness/run-all-scenarios` on main and raises one pain per red scenario.
- (c) Both.

## Choice
(b): `modules/clock/user-jobs.d/red-scenario-check` (daily 05:15, timeout 60 s: the tick only starts a detached transient user unit (`systemd-run --no-block`, RuntimeMaxSec 3000) and returns, so the clock-user-jobs budget of decision 0202 still fits (lesson 2633); the unit holds a flock and skips when the same unit still runs). It reads the `FAIL NAME` lines of the runner and calls `tools/pain-raise --kind scenario_red --subject NAME` once each. Green: nothing. If the runner dies with no red line, one pain with subject `run-all-scenarios`, so a broken runner is never silent. The kind is in the pain catalog (owner tests, diagnose-only), because tests/pain/test_raised_kinds_in_catalog.py (#3025) fails on any raised kind the catalog lacks (corrected in #3045).

## Why
A red scenario is found within a day without anyone keeping a map. (a) needs upkeep that nobody does and is wrong in the same way the path trigger is. Cost of (b): a failure is found up to a day after the merge, not before it; per-PR cost stays small. (c) can come later if a day is too slow.

Community practice (not official docs): a fast subset gates each PR and the full slow suite runs nightly, with late discovery and flaky tests as the known costs ([Daily integration tests, Buddy docs](https://buddy.works/docs/pipeline-examples/daily-integration-tests); [NASA EarthData wiki, core vs full test sets](https://wiki.earthdata.nasa.gov/x/-oG8FQ); [O'Reilly, rings of importance](https://www.oreilly.com/library/view/aspnet-core-2/9781788399760/4e3309db-e33a-481e-907f-ef4980a76744.xhtml)). Path filters are not a reliable gate; a nightly job is the right place to catch what they skip ([Mergify, "path filters are not a CI gate"](https://mergify.com/blog/path-filters-are-not-a-ci-gate)). No Stack Exchange answer was read. Reddit: asked via broker (PR body).

## Undo
Revert the PR.
