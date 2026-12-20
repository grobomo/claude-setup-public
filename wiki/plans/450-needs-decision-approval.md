# Plan: "Needs decision" and "Needs approval" (#450, #559)
<!-- Index: Needs decision vs Needs approval || active, #450, #559 -->

Status: done 2026-12-15 (phase A built in #582; B and C are manager practice; decision 0069).

User (#559, 2026-12-15): "I want all 'needs you' status to be renamed 'needs decision' and have manager make all decisions with issue cards and decision records required. Then all issues with gsu plans requiring to be ran and deployments needing approval should be moved to new status 'needs approval' so I know there is something pending me to approve, not decide. Manager is in charge of decisions now unless I interrupt and override."

Decision: wiki/decisions/0069-needs-decision-vs-needs-approval.md.

## What the user sees today
- App list group "Needs you" = card in "Waiting on user" OR any open ask marker (serve-comms-app.py shown_status, #127/#189).
- So #559 (ask: "gsu ran|hold") showed as "Needs you", though it only needed a gsu run.
- Board status "Pending approval" exists (#455) and shows under its own name.

## Phase A -- app labels (worker card, p0-of-450)
Plan review (fresh subagent, 2026-12-15) found the spots below; line numbers are from main at that time.
1. Approval = card status "Pending approval" OR an explicit `<!-- ask-kind: approval -->` marker in an open ask comment (written by tools/approval-queue ask/queue-ask). No guessing from option words ("deploy now?" can be a decision; "run | later" can be an approval).
2. Server: replace the single `dot` (serve-comms-app.py ~2678) with a group per card: "Needs approval" | "Needs decision" | none. shown_status (~119) takes the approval flag. Issue page (~3035) and comment text (~2499) inherit it.
3. List (JS ~3268, sort ~2690): group headers from the per-card group; Needs approval first, then Needs decision, then the rest.
4. Dot: both groups keep a dot (the user may override decisions); Needs approval gets the stronger style. The unread-comment dot (~3272) is unchanged.
5. ansfix (~3246): answering clears the group for both kinds; only "Waiting on user" is rewritten to Queued (Pending approval stays until the gsu run).
6. Bell/updates feed: FEED_GROUPS (~2784), feed_group (~2819), UG (~3503), the LLM prompt (~2883): "needs-you" -> "needs-approval" and "needs-decision". Bell fires for needs-approval only.
7. tools/approval-queue: the ask text and queue-ask add `<!-- ask-kind: approval -->`.
8. README (~35) and every user-facing "Needs you" string follow.
9. Tests: shown_status/group (Pending approval; marker ask; plain ask; Waiting on user; comment with two asks, one approval -> approval), feed_group, approval-queue ask text carries the marker.

## Phase B -- manager rule (manager, now)
- The manager answers every non-approval ask itself: a card + a decision record (wiki/decisions) per decision, the answer posted on the card. The user overrides by commenting.
- Asks to the user only for: a gsu run, a deploy/approval tap, a new secret or security boundary, anything that cannot be undone. Those cards go to "Pending approval".
- Protected-path PRs: the manager reviews and merges (0068). Not an approval ask.
- Record: memory, global calibration log.

## Phase C -- sort the board (manager)
- Every "Waiting on user" card: decide it (B) or, if it is an approval, move it to "Pending approval" (the router and ansfix still treat Waiting on user as waiting, so approvals must not stay there).
- Target: `tools/board list "Waiting on user"` prints nothing that is not a fresh user override.

## Not done (and why)
- No rename of the GitHub status options. Renaming via the API replaces the option list and can reset every card's status; the names appear in 40+ places in code. The app label is what the user reads. Revisit only if the user asks.

## Checks
- Phase A: app screenshot: a Pending approval card and an ask-kind approval ask show under "Needs approval"; a plain ask shows under "Needs decision".
- approval-queue: a Pending approval card with no steps file is kind "you" (listed, not planned); add a test for a new-secret card.
- Phase C: board list as above.
