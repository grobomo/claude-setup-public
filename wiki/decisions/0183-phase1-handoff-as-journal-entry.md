# 0183: A runner handoff is a journal entry of type handoff (#2265)
<!-- Index: 0183 Handoff stored as a journal entry, type handoff (closes gap 5 of the Phase 1 exit report) -->
Topics: workers

Status: accepted (manager decides, decision 0069; card #2265, part of #1728)

## Context
The Phase 1 plan left one question open: does the contract carry the runner's handoff as a message type or as a journal entry type (wiki/plans/rebuild-phase-1.md:100, proposal: journal entry). The handoff schema (master plan 6.5, line 244) is status, summary, next step, questions, evidence paths, pain. The runner writes it after a run, and the next run's brief reads "its last journal entries and handoff" (master plan line 229).

What the live code does today:
- Journal: table `journal(id, task, type, agent, at, body)` indexed by task (modules/hub/migrations/001-init.sql:60-68). `POST /journal` takes `{task, type, body}` where `type` is a free string and `body` an object (modules/hub/contract/hub-api.json:425-441; modules/hub/routes.py:309-316). `GET /journal?task=` lists a task's entries in insert order (modules/hub/routes.py:318-320).
- Message: table `message(id, from_agent, to_agent, type, body, at)` indexed by recipient (modules/hub/migrations/001-init.sql:42-50). `body` is a plain string (modules/hub/contract/hub-api.json:315-333). `GET /messages?to=` lists by recipient (modules/hub/routes.py:293-295).
- Neither route validates `type` against a list, so no code change is needed for either option.
- The how-to already shows a handoff as a journal entry (wiki/howto/use-the-hub-api.md:92-97).

## Options
- (a) Message type `handoff`: addressed to an agent, body a string.
- (b) Journal entry type `handoff`: keyed by task, body an object.

## Choice
(b). A handoff is stored as a journal entry of type `handoff`, with the schema fields as the `body` object. The brief builder reads the newest `handoff` entry of `GET /journal?task=`. No contract or code change.

## Why
- A handoff belongs to a task, not to a recipient: the next run of the task may be a different agent. The journal is indexed by task; messages by recipient.
- The body is structured (six fields). Journal `body` is an object; message `body` is a string, which would force JSON-in-a-string.
- One query gives the task's whole history (entries plus handoffs), which is what the brief needs.
- The journal is append-only history, so older handoffs stay readable.
- Cost: the reader filters by `type` client-side, as no type filter exists on `GET /journal`. Add one later if lists grow long (Phase 4).

Community check: none, an internal storage choice already consistent with the live schema (global rule 7: no outside option to compare).
