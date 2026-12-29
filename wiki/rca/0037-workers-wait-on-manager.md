# 0037: workers wait on the manager
<!-- Index: RCA 0037: workers idle or blocked while work waits on the manager || every undecided case falls back to one reviewer; the agent built to share it never went live -->

Found: 2026-12-28 23:19 CST, by the user ("ive seen this happen frequently, can you address the root cause of workers waiting on you with automation?"), card #3957. Fix: the cards under Prevention.

## Symptom
Over 24 h to 2026-12-29 03:47 CST (`tools/measure-worker-busy --causes`):

    worker  busy  p0-standby/none
    claude2  52%   158 min
    claude3  41%   232 min
    claude4  29%   505 min
    claude5  40%   634 min
    claude6  54%   (pinned to #1199)

Fleet busy over the last 3 h: 36%. At 03:42 the router's low-supply reasons were B185 (manager label), C7, D3, G83 (P0 on, not a P0 card), H10. The planner shows 149 open delegates, the oldest 57 h old.

Worker PRs wait for a hand review. The review agent logs each PR that needed the manager. In 62 of them its draft said "ok" and the manager's verdict was also ok. Those PRs still waited a median of 42 min each, 205 h in total.

## Timeline (CST)
- 2026-12-17: review agent cards #1183 and #1184 built. It ships in dry run: it writes drafts but sends nothing until `review-agent/briefing-on` exists.
- 2026-12-28 to 12-29: the manager handles one secretary item at a time. In this session these PRs waited on its hand review: 3408, 3455, 3567, 3585, 3589, 3610, 3613. Main went red twice on README tests that no PR ran (tools, monitoring). The planner posted 1 Plan in 5 ticks.
- 2026-12-29 03:48: `briefing-on` is still missing and `tools/cutover get review` prints `old`.

## Cause chain
1. Why are workers idle? P0 is on (#1728), so a worker may start only a P0 card, and no P0 card can start (cause G). Four of five workers spent 158-634 min in p0-standby/none-startable.
2. Why can no P0 card start? P0 cards come from the planner splitting delegates, and the manager writes those delegates. Supply is thin for three reasons:
   - The planner posts little. The claim gate refuses many drafts. A post that times out after 60 s keeps its draft, but no later run posts the kept draft (start-planner-run:928).
   - A split skips any Plan item whose files overlap an open PR (log: "overlap with an open PR, skipped: dl-ed946af1 ... (PR 3603)").
   - The 185 cards with the manager label cannot go to a worker at all.
3. Why do open PRs stay open so long? Every PR the machines cannot settle goes to one reviewer, the manager:
   - guarded PRs (needs-main-review, tools/review-worker-pr:344)
   - protected tier S paths
   - auto-reviews that were refused
   - every console-runner PR, because each one re-pins wiki/queue/3512.steps

   A refresh slot held by such a PR also blocks approved PRs queued behind it (3555 and 3491 behind 3567). When main is red, unrelated PRs fail too and spend their fix runs, up to the hard cap of 5 (PR 3583 hit it). Main goes red because README name tests are mapped only to the README file, so a PR that adds a tool or folder never runs them (tools/local-tests.d/tools-readme-2394.conf:1, tools/local-tests.d/monitoring-readme-1728.conf:1).
4. Why does it all fall back to the manager? Decision 0136 meant tier S to be the only manager gate left, but every case the machines cannot settle still goes to the manager, and nothing bounds that path. Each gate was added one at a time, with "else the manager reviews by hand" as its safe default (decisions 0068, 0133, 0141). Nobody set a budget for how long anything may wait on the manager. The automation built to share the load, the review agent, never went live: 12 days in dry run, with no card to take it live. Even its briefs run only every 15 min (modules/clock/user-jobs.d/brief-manager-pr:4-5), though decision 0247 says "A job that decides how fast work flows (planner, routing, review, replies) uses the 1-min lane or an event".

   More wait paths of the same kind:
   - A card whose PR got needs-main-review counts as waiting on the user, so the card waits too (tools/route-cards-to-workers:2661).
   - Bot PRs have no owner loop. update-wiki-daily opens its PR and never rebases it. PR 3586 had one conflict and waited 4 h.
   - Flag answers and secretary items also wait on the manager.
5. Why did nothing catch it? No meter counts minutes spent waiting on the manager, and no alarm fires on it. measure-worker-busy names the idle label (p0-standby), not that the manager is the cause behind it. Each symptom got its own delegate (15+ in this session), so the class itself never got a card.

## Why tests missed it
Each gate has tests that it refuses the right PRs. No test or scenario checks the flow as a whole: that a worker is never idle for long while the only thing missing is the manager.

## Why nobody noticed sooner
The user noticed it, repeatedly ("ive seen this happen frequently"). The manager saw each case on its own, as a secretary item, and fixed or delegated that one case.

## Options (research, rule 7)
- A. Turn the review agent on in stages.
  - Stage 1: briefs go live on the 1-minute lane, so the manager decides from a brief instead of reading the whole diff. This shortens each review, but the manager is still the reviewer.
  - Stage 2 is new code, not a switch: the agent is read-only (modules/review-agent/README.md:5) and has no approve path. On refused auto-reviews and non-tier-S guarded PRs, an "ok" draft approves through tools/approve-pr --head SHA. Conditions: green CI at that head, no protected path, a diff-size cap, and a kill switch. Tier S stays with the manager.
  - Before stage 2, verdicts.jsonl must also record the manager's send-backs. Today a send-back shows as "superseded" (20 ok drafts), so 62 matches is a floor on agreement, not an error rate. Gate stage 2 on at least 50 logged finals with no "ok" draft overruled.
- B. Pin-only PRs get a machine check. When a steps-file diff changes only hashes and each hash equals the file at the PR head, no hand review is needed. This changes a tier S gate, so the user must say yes; nothing may wait on that yes.
- C. Planner supply:
  - repost a kept draft on the next run
  - an item that overlaps an open PR becomes a card blocked "after PR M", instead of being skipped
  - the claim-gate refusal causes (dl-e4c4c9e1)
- D. Manager-wait meter and alarm. Record when each PR, card, flag or item starts and stops waiting on the manager. When a worker is idle and the oldest manager wait is over 30 min (a setting), raise pain kind idle_with_work (runbook route-now). Also alarm on any single wait over 2 h. Show the oldest wait in SESSION FACTS.
- E. Keep main green. Map README name tests by folder and extend the guard to every README conf (dl-24ee87cb, dl-825089fb).
- F. A second manager session that also reviews PRs. Rejected: two manager task lines (decision 0124 keeps the manager's task line the one exempt source) and two reviewers for one tier S OK (decision 0136).

Community opinion (Reddit r/EngineeringManagers, not official docs):
- "You are the final gate, but should not be the only gate" ([2] points, thread 1).
- From the same thread: "We do auto approval for low risk PRs ... even with that we're still bottlenecked" ([1]).
- "Have an AI review each pull-request and give it a risk score ... Give a proportional amount of scrutiny ... Use cycle-time metrics to evaluate the review time vs the risk score" ([8], thread 2).

So: A and D together (risk-based review plus a cycle-time meter), and supply fixes (C), because auto-approval alone still left that team blocked.

Existing projects (web search "github risk-based auto approve"): CodeRabbit, cubic, Greptile and Cursor all offer low-risk auto-approval. Vercel reports that 58% of the PRs in its largest monorepo merge with no human review (a vendor's own report). These are hosted products, and rule 6 would apply to any of them. The repo's own review agent already does the same job, so build on it.

Choice, in card order (a fresh-subagent review at 04:15 CST changed the order and added cards 2, 6 and 7):
1. D, the meter and alarm (depends on nothing; it measures every later card).
2. A stage 1: briefs on the 1-minute lane, then live.
3. The manager's final verdict, send-backs included, logged in verdicts.jsonl, with a test.
4. E, keep main green (independent, early).
5. C, planner supply (independent).
6. Manager-label cards that already have a spec go to workers.
7. Bot PRs get an owner loop: rebase or close (update-wiki-daily first).
8. A stage 2, behind the kill switch and the sample gate (needs 2 and 3).
9. B, pin-only check: an approval for the user, nothing waits on it.

## Fix
None in this page. Each fix is a card, and its PR names this RCA.

## Prevention
- D is the class guard: any new gate that falls back to the manager shows up on the meter within 30 min.
- Rule for new gates: a gate whose default is "the manager reviews by hand" must also name its automatic path (or its meter) in the same PR.

Sources:
- https://reddit.com/r/EngineeringManagers/comments/1xkhxa3/team_lead_drowning_in_aigenerated_prs_how_do_you/
- https://reddit.com/r/EngineeringManagers/comments/1wyoxt9/how_are_you_keeping_pr_review_from_becoming_the/
- https://vercel.com/blog/58-percent-of-prs-in-our-largest-monorepo-merge-without-human-review
- https://docs.cubic.dev/ai-review/auto-approval
- https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/incorporating-changes-from-a-pull-request/automatically-merging-a-pull-request
