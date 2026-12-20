# 0022: the secretary replaces per-issue Claude workers (supersedes 0001)
<!-- Index: 0022 Secretary replaces per-issue workers || supersedes 0001 -->

Status: accepted (user on card #44, 2026-12-07: "Ok yes close this,
use secretary instead").

## Context
Decision [0001](0001-github-issues-workflow.md) planned a timer that
starts a separate Claude run per GitHub issue (one PR per issue). The
server has RAM for one Claude only (decision 0012), so that cannot run
next to the interactive session.

## Options
1. Keep 0001: per-issue `claude -p` runs (needs RAM we do not have).
2. The secretary ([plan](../plans/github-secretary.md), card #56): one
   session gets GitHub items one at a time; replies are relayed.

## Choice
2. The secretary. 0001 stays as history. The loop brake from
[0011](0011-mark-claude-comments.md) (max runs per hour) is not needed:
nothing starts a Claude per comment; the `[claude]` marker still
keeps Claude from answering itself.
