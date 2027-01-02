# 0345: a bounded clock job owns the delegate backlog (#4880)
<!-- Index: 0345 Delegate backlog drain job || 5 oldest keys per run: dead, carded or full spec; growth alarm -->
Topics: planner

Status: accepted. Extends 0343 (it left drafts and keys over 24 h "to the planner").

## Context
145 drafts and 148 old keys had no card and no actor (RCA 0218). Hand refiling followed watchdog alerts.

## Options
- a) Planner LLM folds or files each key: unreliable lane, no bound.
- b) Deterministic clock job, 5 keys per run, board read once, fail closed.
- c) Dead-letter everything over 24 h.

## Choice
b). tools/drain-delegate-backlog, launcher modules/clock/user-jobs-fast.d/drain-delegate-backlog (every 5 min, flock). Verdict per key: dead (closed card, closed cited cards, same-title newer key, too short), carded (open card titled with the key), else promote: a new delegate "Plan: ... supersedes KEY ..." quoting the old text, which the filer (0343) files. A run appends a count to delegate-backlog.jsonl; delegate-ledger --summary shows "backlog N" or "BACKLOG GROWING a -> b".

## Why
- No LLM: deterministic, testable, each verdict has a reason written in the ledger.
- Promotion keeps the old text, so nothing is lost; the filer's cap (5 adds per run) and 24 h rule still bound the board.
- Kill switch: remove the launcher (same as 0343). Reddit: not asked (internal state); practice source is 0340 (dead letters, idempotency).
