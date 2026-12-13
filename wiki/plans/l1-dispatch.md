# Plan: cards reach workers without me (#239, #264)

Status: reviewed 2026-12-13 by a fresh subagent (findings folded in); build next. The user, #264: "I don't think you should be queueing cards for claude2 ... The secretary or router should be dispatching work to each claude instance, your job is monitoring processing and thinking of how to improve them". #239: "Claude2 has been idle since 00:35". Supersedes the "I add worker-ok at triage" gate of [route-cards-to-workers.md](route-cards-to-workers.md) (decision record [0048](../decisions/0048-l1-dispatches-worker-cards.md)).

## Problem (checked 2026-12-13)
A card reaches a worker only after two manual steps by me: the `worker-ok` label and a "[claude] Plan:" comment (`tools/route-start:130`). #264, #265, #266 had the label but no Plan, so they never started; claude2 sat idle 40+ min.

## Design
1. Shared check `tools/worker_card.py` (built in step 1), used by L1 and route-start:
   - author is the owner login (L1 fetch gets `author` too)
   - deny words, any case, whole words, in title, body and the brief/plan text only (long threads mention "gsu" or "tokens" in passing; owner comments reach L1, which judges them): sudo, gsu, as root, root user, /root, /etc, ~/.ssh, .env, secret(s), api key, password(s), publish, public repo, make public, force push, git push, rm -rf, chmod, dnf, systemctl, curl | sh, P0, urgent. List in the code: `tools/worker_card.py`.
   It only says no. The real bounds stay: the worker is a separate user without my tokens, its rules forbid merge/main/services (`route-start:46-59`), and every change passes my PR review and tools/ship.
2. route-start, hardened:
   - Plan = newest owner comment whose text starts "[claude] Plan:" (line start, not anywhere).
   - else Brief = newest owner comment starting "[claude] [L1] Brief:" (say adds "[claude] ", `tools/secretary:925`).
   - Brief goes in as "L1 summary, not agreed by the user"; the rule says "do the card as the brief describes; one PR, about 300 lines".
   - runs the shared check at start time too (catches later edits and hand-added labels).
3. L1 dispatch (`triage-issue-with-l1 dispatch N`): asks L1 for `worker_ok` (bool) and `brief` (string, cut to 1200 chars in code), with the worker-ok criteria in its prompt (no sudo, secrets, publishing, user decision; one PR). L1 sees only owner comments. Firewall scan covers the brief. Order: `say` the brief first; add the label only if `say` succeeded; a refusal (open ask, placeholder) = no label, logged. Fields optional in old triage output (old tests stay green). Skips: card already has a Plan or Brief, STOP-ALL, usage pause, off switch.
4. Sweep (the idle fix): every wake run (2 min), at most 2 dispatch calls per run and 30 per day (own budget, not the triage cap of 20). Candidates: open Queued cards, no worker-ok, no dispatch marker for the current body hash. Marker file STATE/dispatch/N = body hash + answer, so a "no" is not repeated until the card changes. Covers cards made before L1, cards I create, skipped labels, cap/model failures.
5. Off switch `L1_DISPATCH=0` in the env file the secretary unit loads (check which; `run-secretary.sh:12`), plus STOP-ALL.
6. Monitoring (my new job): the daily reflection lists auto-dispatched cards, worker PRs rejected, labels removed after 2 failures, and minutes a worker sat idle while a Queued card had no label.

## Tests (fake gh, fake model, fake say)
- yes + clean -> brief then label; say fails -> no label
- each deny word (case, word boundary; "rooted" passes); deny word only in a non-owner comment -> not seen by L1, not counted
- non-owner author -> no; P0/urgent -> no; model fail / bad `worker_ok` type -> no
- brief > 1200 chars cut; brief with the fence tag or "Plan:" at line start stays data
- route-start: Plan only, Brief only, both (Plan wins), neither (exit 2), Brief from another login ignored, "Plan:" mid-text ignored, deny word added after label -> exit 2
- sweep: budget per run/day, marker skips, body change re-queues, STOP-ALL/pause/off -> nothing
- end to end: router starts the worker, prompt holds the brief
Mutations: label before say; Plan matched anywhere; deny check removed from route-start; author check skipped in dispatch.

## Steps
1. Shared check + route-start hardening (Plan at line start, Brief, start-time check). Ship. Built 2026-12-13: tests `tests/test_worker_card.sh` (19) and `tests/test_route_adapters.sh` S20-S27; 8 mutations caught.
2. L1 dispatch command + tests. Ship. Built 2026-12-13: `triage-issue-with-l1 dispatch N`, tests D1-D26 in `modules/l1-support/tests/test_triage_issue_with_l1.sh`; 10 mutations caught (label before say, owner-only comments, pre-check, brief deny check, brief firewall, brief cut, cap separation, Plan/Brief skip, closed card). Known gap: if `say` works but the label fails, the card has a Brief and no label, and later runs skip it (Brief present). Monitoring (step 4) lists such cards; fix by hand with `gh issue edit N --add-label worker-ok`.
3. Sweep in the wake run, dry-run first: print the cards it would label; post the list on #239; then on. Built 2026-12-13: `tools/dispatch-queued-cards` (tests Q1-Q18, 12 mutations caught): Queued cards without worker-ok, board order, 2 per run, 240 s per call; marker per card (hash of title + body) after a yes, no, or Plan/Brief skip, so a "no" is not asked again until the card changes. Dispatch now exits 4 (already labelled/briefed) and 5 (gh error, retried). Wake hook: `DISPATCH_ENABLED=1` in `claude-wake.env` runs it before the router (`timeout 600`; wake tests 18-20, 3 mutations caught). Off by default until the dry-run list is posted on #239.
4. Reflection metrics; after 10 auto cards, report accept/reject on #239. Built 2026-12-13: `tools/report-l1-dispatch [--days N]` (tests in `tests/test_report_l1_dispatch.sh`) lists cards L1 labelled, refused, errors, and Brief-without-label cards; the daily reflection saves it as `l1-dispatch.txt` (mutation: wrong file name -> test fails). The dispatch log now records `say:` and `label:` errors apart (test D6). Sweep turned on 2026-12-13 (`DISPATCH_ENABLED=1`).

## Undo
`L1_DISPATCH=0`; `gh issue edit N --remove-label worker-ok`.
