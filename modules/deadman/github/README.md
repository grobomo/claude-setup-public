# Pod watch: GitHub beat check
<!-- Index: Pod watch GitHub beat check (#2829) || scheduled check of beat comments -->

Alerts when a node's beat comment stops updating. Runs on GitHub, so it works while every node is down.

First-time steps (manager):
1. Make one issue for the beats. Each node keeps one comment on it whose body holds `<!-- beat:NODE -->`.
2. In the board repo set variable `BEAT_ISSUE` to its number.
3. Copy `pod-watch.yml.template` to `.github/workflows/pod-watch.yml`.
4. Run the workflow by hand (workflow_dispatch) and check the run log.

Rules: a beat older than 45 min is stale. Some stale: one alert issue per node. All stale: one "whole pod down" issue. Fresh again: comment and close. A second run never opens a duplicate.

Test: `bash tests/deadman/test_github_beat_check.sh`

Parts:
- `check-beat-comments.py`: the checker the workflow runs.
- `pod-watch.yml.template`: the workflow, to copy.
