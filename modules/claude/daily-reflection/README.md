# claude/daily-reflection

Daily reflection on the issues (#206). Plan: [daily-reflection.md](../../../wiki/plans/daily-reflection.md)

Status: stage 1 (facts) built. Stages 2-3 and the timer: planned.

## Stage 1: facts (no model)

    S=collect-issue-facts.py
    python3 -I $S OWNER/REPO --days 1

Counts per type label (ux, process, infra, research, bug), closed and reopened cards, median hours in each board column before a move. `--json` for the next stage. Exit 0 ok, 2 error. Needs gh with read access.

## Test

    cd tests
    sh test_collect_issue_facts.sh
