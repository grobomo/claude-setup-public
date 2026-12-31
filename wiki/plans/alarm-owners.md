# Plan: every alarm has an owner and a state (#4458, part of #1728)
<!-- Index: Alarm owners (#4458) || every alarm shows owner + state; unowned 30 min files one card -->

Status: draft 2026-12-30. Card #4458 (planner draft dl-62a10613). Builds on [alarm-resolution](alarm-resolution.md) (#1172: escalation ladder), [alarm-agent](alarm-agent.md) and the [alarm runbook](../howto/alarm-runbook.md). No RCA: this is a new feature.

## Ask (user, 2026-12-30, 21:16 CST)

"Lots of alarms going off, is anyone looking into them? Is there a better way to present these alarms? I can't really tell where one ends and the next begins."

Two problems: (1) nobody can see whether an alarm is being handled; (2) the app shows alarms as a flat run of text lines. The runbook names an owner per alarm family, but that is a static page; the live line never says who has it now.

## Today's alarm sources (found by grep)

Source: `grep -n 'a\[' tools/worker-alarm` and `out[`, read 2026-12-30. All lines come from `tools/worker-alarm show` (key -> line); the office watchdog and the app both read that output. `deploy-alarm.txt` is read by the watchdog (alarm-resolution step 1).

Key families and the fact that names an owner (the router already has each fact):

- router:off, router:dead, router:errors, router:db. Owner fact: none per alarm; the manager owns the router. State from the router heartbeat. Default owner "manager (standing)".
- router:allidle, router:nocards, flow:lowsupply, flow:slowdispatch, flow:assignidle:W, lowbusy:*, busy:unreadable:*. Owner fact: a card that lists the alarm key in its title or a standing card (file-standing-card). None today: this is the biggest gap.
- W:startfails, W:blocked (NOT LOGGED IN, EXAM FAILED), W:cap. Owner fact: the card in the line, and its row in routes.db; NOT LOGGED IN is the user (Pending approval).
- W:stuck:CARD. Owner fact: routes.db row (state review, PR), fix count n_fix and noted=1 (cap hit). At the cap no run comes, so the owner is nobody.
- W:crashed:CARD, W:long:CARD, W:hung:CARD. Owner fact: the running row in routes.db (card, worker, pid). The worker is the owner while the row is running; the router frees a crashed row.
- W:hostbusy. Owner fact: the router's own hold (verdict host-busy). Self-clearing; owner "router".
- oldpr:N (OLD PR). Owner fact: a fix run for PR N, a send-back (review state in routes.db), or a hold for the P0 (STATE/P0 file; the alarm already skips PRs held for another card, #1838). Also a PR that is a draft is skipped.
- oldpr:stuckapproved:N:HEAD, oldpr:stall:N. Owner fact: none today (the sweep logs "waits on the manager").
- oldpr:check (gh error), retired-key line (flow:retiredkey), W:disk / label:disk. Owner fact: none; standing owner "manager".
- deploy:* and "merge lock busy" (watchdog). Owner fact: none.
- remote:HOST:down (watchdog). Owner fact: none.
- gh limit alerts (alert-gh-limit). Owner fact: its own once-per-window alert; none for follow-up.

## Design

One small resolver, `tools/alarm-owners` (new, a Python module plus a thin CLI; read-only). Input: the key and line from `worker-alarm show`, plus facts read from files the router writes: the heartbeat, routes.db (rows and fix counts), STATE/P0 and P0-release, and the open-card list. It does not edit the router or worker-alarm. Output per key: owner, state, why, since.

States (exactly three, shown as words):

- new: no owner fact found. The 30 min clock runs from first seen (worker-alarm.json already keeps "first").
- being worked: an owner fact exists and is live. Owner text names it: "worker claude3, card #N", "fix run for PR N", "held for P0 #M", "card #K", "standing: manager".
- resolved: the key left the list. Kept for 1 h in the display (grey), so the user sees it end rather than vanish; then dropped.

Owner order (first match wins): a running routes.db row for the card; a fix run or send-back for the PR; a hold for the P0; an open card that names the key (or the PR number); a standing card for the family (file-standing-card); else none.

Unowned for 30 min: `tools/file-unowned-alarms` (new; run by the watchdog's existing 5 min timer, no new timer) files ONE card for the planner (title "Alarm KEY: no owner", body the line, first seen, runbook row, what was checked). It never pushes to the user (user rule 2026-12-28). Exactly-once: a state file `alarm-cards.json` maps key to card number, written before the board call is confirmed with a pending marker, so a crash between the two cannot file twice; a key with a card is "being worked: card #K" from then on. Cap 3 new cards per hour; over the cap the lines stay "new" and one summary line says so. STOP-ALL files nothing.

Worked examples (from the card; live state not re-checked here):

- PR 3966 held for the P0 and PR 3876 held for the P0: owner fact is STATE/P0. Shown "being worked: held for P0 #M", no card. These are the lines the user saw as unowned alarms; the hold was never named.
- PR 3832 past the fix cap: STUCK PR with noted=1. No owner fact. After 30 min: one card "Alarm W:stuck:CARD: no owner" for the planner; then "being worked: card #K".

## Display: one alarm, one block

Each alarm is a bordered block with a gap between blocks (ux-principles: little chrome, plain words, one box per question, #3733, #4287). Fixed layout, 38 columns on a phone:

```
+------------------------------------+
| STUCK PR   claude3        new 34m  |
| #3832 PR still needs a fix after   |
| 2 fix runs                         |
| Owner: none (card in 0 min)        |
+------------------------------------+
```

Rules: first line = what + who + state + age; line 2 = the plain sentence; last line = Owner. Colour: red only for danger (#969), so state uses words and a left border: new = amber, being worked = neutral, resolved = grey. At most 10 blocks (as today) with "N more" at the end; a family with 3 or more lines of the same key family merges into one block listing the items (grouping by cause, not by count). Each block is a real element, so the phone reads it as a unit; blocks are at least 44 px high targets, and tapping opens the runbook row.

The app reads a new JSON from `tools/alarm-owners --json`; `worker_alarm()` in serve-comms-app.py adds an `items` list next to `lines`, so older clients keep working. Before building any UI, read wiki/ux-principles.md and add a principle "an alarm is one bounded block with owner and state" with its test.

## Research (rule 7)

Community opinion (Reddit, via the router broker; opinion, not official docs). Neither thread answers the question directly: no thread covers alert ownership, a 30 min unclaimed rule, or phone alert display, so these are only indirect support, and the 30 min rule stays our own design:

- Ownership gap: alerts often belong to one team but land on whoever is on call ([r/sysadmin escalation thread](https://reddit.com/r/sysadmin/comments/1yvpqjz/rant_anyone_else_work_somewhere_with_idiotic/), OP only). Supports a named owner per alarm key.
- Make non-response visible: record who did not answer and escalate (1 commenter). Supports filing a card with the age and the missing owner, not a silent default.
- Decline misrouted work and send it back (1 commenter); write runbooks so the front line can resolve repeatable issues (1 commenter). Supports the runbook link on each block.
- Buffer alert storms with a queue and page a human only for serious issues ([r/devops alert thread](https://reddit.com/r/devops/comments/1yau4mc/sre_agent_alert_ai_investigation_humanreviewed/), 1 commenter each). Supports grouping and our no-push rule.
- Deterministic control flow with labels as the state machine (about 4 commenters), and ignore events from the bot user to avoid self-trigger loops (OP). Supports a fixed state set (new, being worked, resolved) and a resolver that skips its own filed cards.
- Use "Related to #", not "Closes #", so an issue is not closed before verification (OP). Our unowned-alarm card should reference the alarm, not close it.
- Alert on absolute figures for the specific item, not percentages (1 reply, a cost thread). Weak fit: noted, not adopted.
- Gaps: comment scores were mostly not shown; nothing on mobile alert UI. The phone block design rests on the docs below and wiki/ux-principles.md, not on Reddit.

Official and vendor docs:

- Every alert needs an owner (a team that maintains it and responds); alerts without ownership are ignored ([Grafana: owner and what it covers](https://grafana.com/docs/learning-hub/design-actionable-alerts/03-dimensions-and-ownership/12-owner-and-what-it-covers/), [Grafana best practices](https://grafana.com/docs/grafana/v13.1/alerting/guides/best-practices.md)).
- A named owner per alert event, with a runbook ([AWS Well-Architected OPS10-BP02](https://docs.aws.amazon.com/wellarchitected/latest/framework/ops_event_response_process_per_alert.html)).
- A catch-all fallback must not become permanent ownership; silences need an owner, a reason and an expiry ([Rootly](https://rootly.com/alert-management/alert-management-best-practices)). This is why the 30 min rule files a card instead of leaving "manager" as a silent default.
- Dedupe repeats of one condition; correlate different signals with one cause ([Rootly](https://rootly.com/alert-management/alert-deduplication-and-correlation.md)). Show why alerts were grouped ([New Relic](https://newrelic.com/blog/observability/alert-correlation)).
- Group by service or owner, not by too few labels (grouping on too little hides separate incidents in one message); inhibition keeps lower alerts quiet while a larger one fires ([Prometheus Alertmanager](https://prometheus.io/docs/alerting/alertmanager/), [Grafana inhibition](https://grafana.com/docs/grafana/latest/alerting/configure-notifications/inhibition-rules/)). Our "held for P0" is an inhibition: owner = the P0.
- GitLab grouped alerts by service to cut pager fatigue ([GitLab](https://about.gitlab.com/blog/2022/07/19/reducing-pager-fatigue-and-improving-on-call-life)).

GitHub search (rule 7, second search): no ready project fits (Alertmanager and Grafana OnCall are paging stacks; we have no pager by design). Not adopted; the idea is borrowed, no code, so no rule 6 review needed. Reddit: answered, see the community opinion list above.

## Build cards (each one PR; none touches route-cards-to-workers, worker-alarm, note_case_watch.py or modules/pain/catalog.json)

1. Owner resolver. Files: tools/alarm-owners (new), tests/test_alarm_owners.sh (new, hermetic header), wiki/howto/alarm-runbook.md (one line). Done when: for fake facts (a running row, a fix run, a P0 hold, an open card, nothing) it prints owner and state; the 3 worked examples give "held for P0" twice and "none"; a mutation that drops the P0 check FAILS the test.
2. File the unowned. Files: tools/file-unowned-alarms (new), tests/test_file_unowned_alarms.sh (new), the watchdog unit's ExecStart line. Done when: a key unowned at 29 min files nothing; at 31 min files exactly one card; a second run, and a run after a crash between the two steps, still leave one card; over 3 per hour files no more; STOP-ALL files none; a mutation removing the pending marker FAILS the crash case.
3. Show owner and state in the app. Files: modules/comms-app/serve-comms-app.py (worker_alarm items), the app's alarm rendering (the file that draws the row), modules/comms-app/tests/test_alarm_blocks.py (new). Done when: an owned alarm renders its owner text; an unowned one renders "Owner: none"; items key is present beside lines. Needs 1; run tools/check-comms-app-browser before the push (worker-notes #670).
4. Bounded blocks. Files: the same rendering file and CSS, wiki/ux-principles.md (new principle with test), the test from 3. Done when: at 390 px each alarm is one block with a gap, the block text never exceeds the width, 3+ lines of one family merge, and resolved shows grey for 1 h. Needs 3.
5. Runbook and watchdog link. Files: wiki/howto/alarm-runbook.md (the owner column now says "live owner from tools/alarm-owners"), the watchdog item text. Done when: the watchdog item names the live owner. Needs 1.

Order: 1, 2 in parallel; 3 after 1; 4 after 3; 5 after 1. Card 3 and 4 are one reviewable PR if the diff is under 400 lines.

## Tests (summary of what the plan promises)

- An owned alarm shows its owner (cards 1, 3).
- An unowned alarm past 30 min files exactly one card (card 2).
- Blocks: one per alarm, at 390 px (card 4).

## Open risks

- Owner facts may be stale (a row left running after a crash). Mitigation: the resolver calls an owner live only if its pid or fix run is alive (as worker-alarm's crashed check does).
- Key text with counts restarts the clock (known gap in alarm-resolution); the card key uses the key, not the line.
