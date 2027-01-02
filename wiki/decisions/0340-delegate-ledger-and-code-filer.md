# 0340: Delegates become cards by code: ledger plus idempotent filer (#4834)
<!-- Index: 0340 Delegate ledger and code filer || one state per dl- key; lookup before add; dead letters -->
Topics: planner

Status: proposed.

## Context
Full-spec delegates (tools/delegate rows whose text starts "Plan:" or "Job:" and has Steps or Done when) waited for the planner to turn them into cards by hand (#1728, planner draft dl-871eebec). Nothing showed which delegates were still waiting, or for how long. tools/board add --key (#4710) already puts "dl-KEY:" in the title and a hidden " dl-key: KEY " marker in the body.

## Options
- a) Keep the planner filing by hand. No code, but no bound on the wait and no view of stuck jobs.
- b) A filer that adds a card per delegate with no checks. Fast, but one retry after a crash makes a twin card.
- c) A ledger (one state per key from append-only logs) plus a filer that checks the ledger, then the board, right before each add, and fails closed when the lookup fails; permanent refusals go to a dead list, transient errors retry with capped exponential backoff and jitter.

## Choice
c). tools/delegate_ledger.py holds the states (pending [REASON], carded #N, folded [#N] done, dead REASON); tools/delegate-ledger prints them and a SESSION FACTS summary; tools/file-delegate-cards files cards.

## Why
Practitioner guides agree (web, not official docs): check a stable operation key before a non-idempotent call, bound retries, add jitter so retries do not line up, and send permanent errors straight to a dead-letter list rather than spend the retry budget on them ([dev.to](https://dev.to/beefedai/idempotent-consumers-robust-retry-strategies-2a3c), [GitLab Sidekiq idempotent jobs](https://docs.gitlab.com/development/sidekiq/idempotent_jobs/), [kindatechnical DLQ](https://kindatechnical.com/system-design-interview/exactly-once-delivery-idempotency-and-dead-letter-queues)). The board lookup in any state covers the crash after the add but before the ledger row: the next run finds the card by key and logs it. Reddit: asked via broker.

## Not yet (follow-up cards)
The timer that runs the filer (with its retired-units.d file if it folds one) and the pain signal for a pending job over 60 min; delegate-ledger already exits 1 in that case for the signal to use.
