# 0280: weekly RCA prevention review
<!-- Index: 0280: weekly RCA review || proposed (#4025) -->
Topics: clock

Status: accepted 2026-12-29 (manager, on merge of PR 3627); was proposed 2026-12-29 (claude4, card #4025; manager accepts on merge).

## Context
The user asked for a weekly job that reads every RCA and suggests principles, monitors or checks, filed as cards (part of #1728).

## Research
Community/vendor opinion, not official docs (Reddit not reachable; asked via broker, see the PR). Sources: rootly.com/incident-postmortems/action-items, incident.io/blog/why-post-mortem-action-items-die, sre.google/static/pdf/login_spring17_09_lunney.pdf.
- Review open follow-ups on a weekly cadence; items die without an owner or tracker entry. Cards in the board are the tracker.
- Classify actions (Investigate, Mitigate, Repair, Detect, Prevent) so detection gaps are not forgotten: the prompt asks for the missing check.
- Reddit r/sysadmin (broker query, #3032): fit poor. No thread on postmortem follow-up. The closest point: a tool that reports "up to date" while the system is behind is a silent-green gap, so script your own check of the real state. That supports the hash state file and a twin search over trusting a report.
- GitHub/Stack Exchange search found no ready tool; build on weekly-deep-review (#3968).

## Choice
Tuesday 05:00 clock job (Monday is the token budget review, Wednesday timing, Friday refactor, Saturday file organizer, Sunday deep review). It starts tools/run-rca-review as a transient unit. Max 5 RCAs per run (slow-lane budget, lesson 3955). A sha256 per RCA in a state file means an unchanged RCA is never proposed again; an edited one is. A twin of an open card (board exit 3) is skipped. Cards go to Parked, never Queued.

## Why
Hash dedup is deterministic and free; twin search reuses board's check; Parked leaves triage to the manager.
