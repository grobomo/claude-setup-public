# 0057: a user's worker pin was dropped by the manager, and two answers called the idle worker fine
<!-- Index: RCA 0057: user pin dropped, answers called it fine || a temporary re-pin cleared the user's #1199 pin; manager and receptionist answers missed it; the router stopped every remote pin-step run (#3498, part of #1728) -->

Found: 2026-12-29, manager, from the user's chat corrections (secretary items 8831, 8832, 8838, 8839, 8840). Case #3498. Part of #1728. Extended 15:10 CST, when the restored pin's first run was stopped.

## Symptom
- 2026-12-27 13:05Z, the user on #3498: "make a new issue for pinning Claude 6 to work on this one. Dont let me come back to Claude 6 not working on this again in the future".
- 2026-12-29 07:23:51 CST, the manager ran `tools/pin-worker claude6 4079` (an inode cleanup on the second host). This overwrote the #1199 pin.
- 08:01:44 CST, the manager ran `tools/pin-worker --clear claude6` when that run ended. The #1199 pin was not put back.
- 08:01-14:47 CST (6 h 46 min), claude6 had no pin. The router held it as "idle, no P0 card to start (P0 #1728): p0-standby". The journal shows 4 short runs (08:55, 10:46, 12:04, 13:27).
- 12:08 CST, the manager's reply on #3498: "claude6 is on #1199 work, two levels down" and "it merges once its CI is green". The PR merged at 12:12. Nobody read the pin file.
- 14:30 CST, the receptionist passed on the 12:08 reply as current, 2 h 22 min after it was posted ("PR 3677 is open and approved"). It added "(from the secretary's update, not checked against the files)".
- 14:32 CST, the user: "Claude 6 shows idle since yesterday, and no work on 1199 appears done".
- 14:43 CST, the manager's reply on #3498 explained the idle state with the general P0 rule. Decision 0236 says a pinned worker is exempt from that rule.
- 14:47:48 CST, stopgap: `tools/pin-worker claude6 1199`. The router then logged "claude6: pinned to #1199, nothing to start: pinned" and a pin-step run due in 10 minutes.
- 15:01 CST, the pin-step run started on the second host. The router's next two ticks logged "#1199: leftover claude6 run on HOST with no row -> stop", and at 15:06 it logged "pin-step #1199 claude6: ended, stuck".
- routes.db, table pin_steps: 13 pin-step runs of claude6 on #1199 since 2026-12-28 03:35 CST. Each ended 2 to 9 minutes after it started (10 "stuck", 3 "done"). The router log has the "leftover ... -> stop" line 14 times for #1199.

Cost: the user's explicit "dont let me come back to Claude 6 not working" was broken. Three wrong or stale answers reached the user, and 4 corrections followed in 16 minutes. Even with the pin in place, no pin-step run lasted more than 9 minutes in 36 hours.

## Cause chain: the pin was lost
1. Why was claude6 idle? It had no pin, so the P0 rule held it in p0-standby.
2. Why no pin? The manager re-pinned it to #4079 for a one-off job, then cleared the pin.
3. Why did clearing it not restore #1199? tools/pin-worker keeps one card per worker. A new pin overwrites the old one, and `--clear` deletes the file. Neither saves or names the card it replaces.
4. Why was a one-off job done by re-pinning? #4079 is a pin-of-1199 card, so the existing #1199 pin would have let claude6 take it. The re-pin was not needed, and nothing asked whether a pin already existed.
5. Why did nothing notice? The user's wish ("claude6 on #1199") is written only in the case text. No file says which pins the user wants. No check compares that with the live PIN files. The router's p0-standby line does not say a pin was removed today.

## Cause chain: the answers were wrong
1. The 12:08 reply described claude6 from the card labels and the PR. It did not read the PIN file, so it missed that the pin was gone. Its forward-looking line ("merges once its CI is green") went stale 4 minutes later.
2. The receptionist (modules/comms-app/serve-comms-app.py) adds server updates to the chat turn as "Server updates on this chat since your last answer (facts from the secretary, not from the user)". unseen_updates() keeps only each update's text and drops its time. So a 2 h old update looks current and is labelled as fact.
3. RECEPTION_PROMPT says "Never say you have not checked something: check it." It does not tell the model to check a secretary update against issues.md, recent.md or the case files before repeating it. Nothing enforces the rule: an answer saying "not checked against the files" still reaches the user.
4. The 14:43 reply answered "why idle" with the router's current reason and the general rule, both quoted correctly. It did not read the case body, which holds the user's pin instruction, or the pin log. The claim gate checks that each quote matches its evidence. It cannot check that the evidence is the right source.
5. Why did nothing catch this? Manager posts pass the claim gate only. Receptionist answers pass no check. No test covers a stale update or an update that conflicts with the files.

## Cause chain: the receptionist took a correction of the manager as aimed at itself
- 14:45 CST, the user tapped "reply" on the manager's 14:43 update. The question started "> Claude on #3498: [L4 claude] Why claude6 is idle..." and went on "Please write an rca on why this answer was wrong". The receptionist answered "You're right, and my answer was wrong in two ways". At 14:46 the user wrote back: "I was replying to a ... update from the manager, not a message you wrote".
1. Why did it take the blame? It read "this answer" as its own last answer.
2. Why? The quote it got was only the message text. quote() in serve-comms-app.py (the #80 reply button) copies the text and drops the label the chat shows above it ("update" or "receptionist").
3. Why did the "Claude on #3498" words in the quote not help? RECEPTION_PROMPT has no rule for a question that starts with a "> " quote: answer about the quoted message, and its author's claims.
4. Why did nothing catch this? No test sends a quoted update as the question.

## Cause chain: the router stopped its own pin-step runs
1. Why did each pin-step run end within minutes? The router stopped it. sweep_remote() in tools/route-cards-to-workers stops "a run the host reports as running that no row knows".
2. Why did no row know it? Pin-step runs are kept in their own table, pin_steps (#3580: "own table like splits: card N stays free"). sweep_remote reads only the routes table.
3. Why does the host report it like a normal route? Since #3639 a remote pin-step "runs under the plain card number (worker-ctl takes digits only)". So the host lists "claude6 1199 running", the same as a normal route. sweep_remote was not changed to match.
4. Why did it look like the worker's fault? pin_step_check sees the run gone and no "waiting" line, so it records "stuck". A "stuck" run holds the next try for PIN_STEP_RETRY_MIN (60 minutes). Nothing records that the router stopped it.
5. Why did nothing catch it? No test runs sweep_remote with a running pin_steps row. Nothing counts the "leftover ... -> stop" line, or 10 "stuck" ends in a row.
- Not checked yet: the same line also stopped normal cards, for example #4087 (claude5, 8 times) and #1656 (6 times). They may be runs whose route row had already ended.

## Research
Skipped: the usage pace is lean (weekly limit 90% used), and the rule then says no research runs. The options below come from this system's own decisions and code. Revisit them when usage allows.

## Options
- H. sweep_remote also counts running pin_steps rows as known, so it never stops them. pin_step_check records "stopped" (not "stuck") when the router stopped the run, and "stopped" does not hold the next try. A test runs the sweep with a fake host status and a pin_steps row, and the mutant without the change must fail. The same card checks the normal-card stops above. (chosen, first: it blocks all #1199 pin work)
- A. pin-worker keeps what it replaces: a new pin over a different card saves the old one, and `--clear` restores it ("claude6: restored pin #1199"). `--clear --drop` removes all pins. Each call logs the old and the new card. (chosen)
- B. User pins become a tracked wish: a small file (worker, card, case) written when the user asks for a pin. A router check compares it with the PIN files. A wished pin that is missing raises a pain signal (kind from this RCA's catalog row) with both values. (chosen)
- C. The router's standby line names a pin removed in the last 24 h, for example "pin #1199 removed 08:01 by pin-worker", so any answer that quotes the router sees it. recent.md gets each worker's pin and its last pin-worker line, so the receptionist can check too. (chosen)
- D. Receptionist updates carry their time and a claim label, for example "Secretary said at 12:08 CST (may be stale; check the files; the files win)". A prompt rule says to check every update claim against the files before repeating it. A fixed filter catches "not checked" answers and retries once, then refuses. Unit tests cover the update time, the rule text and the filter. (chosen)
- G. The reply button quotes the author too, for example "> [update, claude on #3498, 14:43 CST] ...". A prompt rule says: a question that starts with a quote is about that message, so answer about its author's claims and do not apologize for a message you did not write. A test sends a quoted update and checks both. (chosen)
- E. Run check-claims on every receptionist answer: one more model call per turn, while replies are already slower than target (#4026, decision 0281). Rejected for now.
- F. A memory note for the manager ("read the PIN file before answering about a worker"). This is a stopgap only, because a note is not a check. A and C make the facts appear without it.

## Fix
- Stopgap, done: the #1199 pin was restored at 14:47:48 CST, and the correction was posted on #3498.
- H first, then A, B and C, then D and G, are delegated as worker cards (part of #1728). Each comes with a test that fails without it (tools/run-mutation).
- The user also asked that a correction should become a rule the receptionist reads on later turns (item 8843). That is a new feature, filed as its own card.
