# Plan: workers never wait on the manager (#3957)
<!-- Index: Plan: workers never wait on the manager (#3957) || RCA 0037 fix cards, in order; decision 0282 -->

Status: decided (decision [0282](../decisions/0282-workers-never-wait-on-manager.md)). Source: [RCA 0037](../rca/0037-workers-wait-on-manager.md), from the user on 2026-12-28 23:19 CST: "can you address the root cause of workers waiting on you with automation?". Builds on [review-queue-agent](review-queue-agent.md) (#1175), which built the agent but left it in dry run. Card order and cards 2, 6 and 7 come from a fresh-subagent review (04:15 CST).

## Goal
No worker is idle, and no PR, card, flag or secretary item waits, only because the manager has not acted yet. Tier S stays a manager OK (decisions 0133, 0136). Everything else gets an automatic path, or at least a meter and an alarm.

Done when, over 24 h: total manager-wait time on the meter (card 1) is down by at least half from its first full day, and no single wait is over 2 h.

## Cards (in order)
Each card names RCA 0037 in its PR. "Test" is the check that proves the card works.

1. Manager-wait meter and alarm (option D). Add event types `manager_wait` and `manager_done` to modules/phase5/events_export.py, next to `user_wait` (decision 0181), built from facts that already exist (decision 0218), so a PR, card, flag or secretary item gets a start and a stop. Wait starts: needs-main-review (tools/review-worker-pr:344), protected and refused alerts in the merge sweep, the "user" mark in tools/route-cards-to-workers (near :2661), a new worker flag, a new secretary item. When a worker is idle and the oldest open wait is over `MANAGER_WAIT_MIN` (default 30), raise pain kind `idle_with_work` (modules/pain/catalog.json:26, runbook route-now). Any single wait over 2 h raises one more signal. SESSION FACTS shows the oldest wait. Test: fake one PR wait 31 min old plus an idle worker -> one signal; the stop row closes it; a 2 h wait -> its own signal.
2. Review agent stage 1. Move clock job `brief-manager-pr` to the 1-minute lane (decision 0247; today each cleanups run, modules/clock/user-jobs.d/brief-manager-pr:4-5). Keep its flock. Then the manager goes live (`briefing-on`, the module README "Going live" steps). Test: the job is on the 1-minute list; with `briefing-on`, a queued PR gets a `brief` item within 5 min of its alert.
3. Log the manager's final verdict. Today a send-back shows as "superseded" in verdicts.jsonl. Record ok, changes (send-back marker) and close as finals, with the head SHA. Test: one fake PR each for approve-pr, a send-back and a close -> 3 final rows, none "superseded".
4. Keep main green (option E). The tools README name test runs on any change under tools/, not only tools/README.md (dl-825089fb). Monitoring and three more README tests were mapped by folder in #4032. Test: the guard (tests/test_readme_parts_confs_map_folders.sh) fails when a README name conf maps only a README file.
5. Planner supply (option C). (a) A draft kept after a post timeout (start-planner-run:928) is reposted on the next run before a new draft. (b) A Plan item whose files overlap an open PR becomes a card blocked on that PR, not a skip. (c) The claim-gate refusal causes (dl-e4c4c9e1). Tests: (a) a kept draft and a run -> one repost and no new draft; (b) an overlapping item -> a card with a block on PR M.
6. Manager-label cards that already have a spec (a "Plan:" line) and need no manager-only step (no gsu, deploy or secret) lose the manager label and go to workers. Test: 3 fake cards (spec, spec plus gsu, no spec) -> only the first is relabelled.
7. Bot PRs get an owner loop: update-wiki-daily rebases its open PR when it conflicts and closes it if it is still open after 24 h (today it only opens it, modules/clock/user-jobs.d/update-wiki-daily:92). Test: a fake conflicted PR -> one rebase; one 25 h old -> closed with a reason.
8. Review agent stage 2 (needs 2 and 3). New code: an "ok" draft on a refused auto-review or a non-tier-S guarded PR approves through `tools/approve-pr --head SHA`. All must hold: CI green at that head, no protected path, the diff under a size cap, kill switch file absent. Turned on only after 50 logged finals (card 3) with no "ok" draft overruled. Tier S stays with the manager. Test: each failed condition -> no approve; all met -> one approve at that head; a moved head -> refused.
9. Pin-only PRs (option B): a steps-file diff that changes only hashes, each equal to the file at the PR head, needs no hand review. It changes a tier S gate, so it is a card in Pending approval for the user. Nothing above waits on it.

## Rule for new gates (enforced by card 1)
A gate whose default is "the manager reviews by hand" must name its automatic path, or its meter start, in the same PR. Card 1 is the enforcer: a wait path with no meter row still shows up, as idle workers with no open wait, and gets an RCA.

## Not doing
- A second manager session (option F): two manager task lines (decision 0124) and two reviewers for one tier S OK (decision 0136).
- A hosted review product (CodeRabbit, cubic): the repo's own agent does the job, and rule 6 would apply.
