# RCA: the assign-of-1199 guard refused 1199's own customer-deploy cards (#5116)
<!-- Index: RCA: assign-of-1199 guard refused customer-deploy cards || #5116, follows #4271 -->
Topics: board-and-github

## Symptom
355 refusals in 24 h: the assign-of-1199 topic guard refused 1199's own customer-deploy cards

## Timeline
The guard (#4271) shipped with a topic list of server words. In the 24 h to 20:58 CST it refused 355 adds: 177 EC-box-no-backslash, 175 SI-invite-endpoint, 3 split adds. At 20:47 a split run hit it (P0 split alert) and the #1199 worker idled (top fleet idle cause, 127 min).

## Cause chain (5 whys)
1. The cards never got created, so the #1199 worker had no work. 2. The guard found none of its words in them. 3. The list held only server-side words (vps, dnf, sshd ...). 4. #1199 is also the customer-deploy track (wiki/plans/new-customer-deploy.md: assisted console, export check page, setup issue page), and the list was written from the title's first half. 5. The planner's label was right; nobody checked the list against the plan of the card it guards.

## Why tests missed it
tests/test_pin_refuses_off_topic.sh had one on-topic case ("Harden sshd on the VPS") and one off-topic case: server words only, so a card on the other half of the topic was never tried.

## Why nobody noticed sooner (missing alarm?)
The refusal is a journal line and a failed add; only the split alert and the idle-cause table showed it. No sensor counts guard refusals per label (follow-up: dl-ac876650 covers the re-file loop).

## Fix
tools/board ASSIGN_TOPICS (still one list) gains customer, console and the stems of the pages the plan lists. The test adds 3 customer-deploy titles and one body naming a listed page.

## Prevention
A topic list for a label must cover every track of the card it guards; the test has a case per track.

## System that prevents it
Enforced by: tests/test_pin_refuses_off_topic.sh
Proof signal: journal lines "shows none of" for customer-deploy cards in 1 h after deploy: 0
Check: bash tests/test_pin_refuses_off_topic.sh
