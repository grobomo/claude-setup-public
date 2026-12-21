# Board field owners: one writer per field (#1821)
<!-- Index: Board field owners || one target writer per board field, current writers with file:line, Gaps; part of #1728 -->
Topics: board-and-github

Phase 6 step 1 (wiki/plans/rebuild-phase-6.md, section 1). The audit tool (tools/audit-board-writers, planned) reads the block below. Line numbers are from main on 2026-12-21; re-grep before relying on them.

## Target writers

```
column: sync
labels: sync
assignee: sync
title: human-or-ingest-at-creation
body: human-or-ingest-at-creation
comments: reply-tools
pr_link: sync
```

Rules: `sync` is modules/sync (hub to board, one direction). "At creation" means never edited later. "reply-tools" are tools/secretary say and the comms app reply route. Break-glass (`BREAK_GLASS=1`) is logged and is not a writer.

## Table (target, one row per field)

```
field     target writer
--------  ---------------------
column    sync only
labels    sync only
assignee  sync only
title     human / ingest, create
body      human / ingest, create
comments  reply tools
PR link   sync (from task record)
```

## Current writers on main

Column (Status and Agent fields):
- tools/board:813 set_status (via move :1129, add :827)
- tools/board:576, :625 Agent field set and clear
- tools/board:817-820 the item-edit calls
- tools/board:605 option list rewrite (field setup)

Labels:
- tools/board:889, :909 remove worker label
- tools/board:952 add manager label (adopt)
- tools/board:1204 add blocked label (block)
- tools/route-act:233-238 swap worker-ok / manager
- tools/route-start:545, :892 add manager
- tools/unblock-cards:229 remove blocked
- tools/secretary:239 add manager
- tools/route-merge-green-prs:551 add manager
- modules/l1-support/triage-issue-with-l1:357, :707-710
- modules/comms-app/serve-comms-app.py:3991, :3993 pin
- modules/claude/daily-reflection/label-issue-types.py:158
- modules/monitoring/leak-scan/scan-all-repos-for-leaks.py:325
- modules/monitoring/repo-fingerprints/check-repo-fingerprints.py:191
- modules/monitoring/heartbeat/check-heartbeat.py:57, :124
  (labels set at issue creation)

Assignee:
- modules/monitoring/heartbeat/check-heartbeat.py:57
  (at creation only)
- no other writer found by grep

Title:
- tools/board:824 now() renames the DOING card
- tools/board:837 add (creation)

Body:
- tools/board:839 add (creation)
- tools/route-start:545 edits body of an existing card

Comments:
- tools/secretary:1965
- modules/comms-app/serve-comms-app.py:519, :4604, :4630, :6807
- tools/deploy-main:280
- tools/route-start:893
- modules/runner/outbox.py:96
- modules/monitoring/heartbeat/check-heartbeat.py:63, :129
- modules/monitoring/heartbeat/check-manager-session.py:128

PR link:
- no tool writes it on the card. GitHub shows
  the link when a PR body says `#N`:
  tools/finish-deploy-requests:171,
  tools/build-merge-batch:234 (PR creation)

## Gaps (two or more writers today)

- Gap: column has one function (set_status) but many callers: tools/board move, add, archive_done. Fix: sync calls it; others exit 0 on cutover `new`.
- Gap: labels have 10+ writers (list above), all outside sync. Fix: route-act, route-start, secretary, unblock-cards, route-merge-green-prs and triage-issue-with-l1 move to hub flags that sync projects. Alert-time labels at creation (monitoring) stay as ingest.
- Gap: title is written at creation (board add) and after (board now, :824). Fix: drop the rename; the status line goes to a hub note (plan step 4.2).
- Gap: body is edited after creation by tools/route-start:545. Fix: move the added text to a comment.
- Gap: comments have many posters. Allowed: they are replies, not state. The audit lists only posters that also change labels or columns.
- Gap: assignee has no sync writer yet; today only creation sets it.
- Gap: PR link has no owner; sync adds it from the hub task record.

## Check

```
tools/check-wiki-numbers
F=wiki/howto/board-field-owners.md
awk 'length>38' $F
```

The second command lists long lines; code blocks must show none.
