# 0052: workers have full control; the manager audits after the fact
<!-- Index: 0052 Workers have full control || accepted -->

Status: accepted 2026-12-13 (user direction #275; plan reviewed). Supersedes the "workers never merge" guard and the deny-check refusal in [0050](0050-workers-plan-their-own-cards.md). Plan: [workers-do-all-work.md](../plans/workers-do-all-work.md).

## Context
The user, #275 (2026-12-13): "workers get their own gsu runs", "You should not be in the worker pipeline at all, you are on the side watching work after it happens", "New claudes get that exact same experience, full control". Today the manager (L4) merges every PR, deploys by hand, keeps every sudo/secret/publishing card, and stands between workers and the user.

## Options
1. Keep L4 as the gate (review before merge, L4 owns sudo). This contradicts the user's direction and is the bottleneck behind #239 and #275.
2. Workers get full control (self-merge on green CI, auto-deploy with rollback, their own gsu plans approved by the user, direct talk with the user). L4 audits afterwards.
3. Option 2 without the rollback or audit. Faster to build, but damage would go unnoticed.

## Choice
Option 2.

## Why
- The user asked for it in so many words.
- The real safety boundary stays the same: root needs the user's gsu yes on a plan they read, and the audit compares what ran with the plan. Separate Linux users and green CI stay too.
- Reviewing after the fact catches the same problems without idle time. Each finding becomes a worker-notes entry, so the workers learn.
- Limits from the review: paths that hold the guards (the gsu tool, the router and deny check, CI, CODEOWNERS) are never self-merged; the user reviews them. The deploy timer applies user-level changes only; root changes still go through a gsu plan.
