# Group watch: GitHub beat check
<!-- Index: Group watch GitHub beat check (#2829) || scheduled check of beat comments -->

Alerts when a node's beat comment stops updating. Runs on GitHub, so it works while every node is down.

First-time steps (manager):
1. Make one issue for the beats. Each node keeps one comment on it whose body holds `<!-- beat:NODE -->`.
2. In the board repo set variable `BEAT_ISSUE` to its number.
3. Copy `check-beat-comments.py` to `modules/deadman/github/check-beat-comments.py` in the board repo (the workflow runs it from there; copy again after each change here).
4. Copy `group-watch.yml.template` to `.github/workflows/group-watch.yml`.
5. Run the workflow by hand (workflow_dispatch) and check the run log.

Rules: a beat older than 45 min is stale. Some stale: one alert issue per node. All stale: one "whole group down" issue. Fresh again: comment and close. A second run never opens a duplicate.

Cost: 4 runs an hour on `ubuntu-slim` (1 core, about $0.002 a minute, each run rounded up to 1 minute) is about $6 a month; on the 2-core `ubuntu-latest` it is about $17, over the $12 Free-plan included amount, and the watcher would stop late in the month.

Test: `bash tests/deadman/test_github_beat_check.sh`

Parts:
- `check-beat-comments.py`: the checker the workflow runs.
- `group-watch.yml.template`: the workflow, to copy.
