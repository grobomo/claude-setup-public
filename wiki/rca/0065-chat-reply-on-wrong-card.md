# 0065: a chat reply tagged new was posted on an unrelated card
<!-- Index: RCA 0065: chat reply on wrong card (a new-tagged chat answer went to an existing card; secretary say did not know which chat it answered) || fixed by say --item check (#4148, part of #1728) -->

Found: 2026-12-29, planner draft dl-58c5a2ad. Part of #1728.

## Symptom

Chat item 8848 (the receptionist tagged it `new`: title "chat (new issue?): ...") was about idle workers. Its reply was posted by hand on #1199, a card about setting up a VPS. On #1199 (item 8881) the user wrote: "Why did you post that on this case? This is to set up vps not troubleshoot idle workers". One wrong comment, one user correction, a card thread polluted.

## 5 whys

1. Why on #1199? The reply was sent with `secretary say #1199` by hand; the answerer picked a card that seemed near the topic.
2. Why was a pick needed? A `new` tag means the receptionist found no card for the chat; the body says "post what matters on the right issue (or open one)", which leaves the choice open.
3. Why did nothing refuse it? `secretary say` had no link to the chat item it answered, so it could not see the `new` tag.
4. Why no link? `say` was built for "a reply to an issue with no queue item"; chat answers reuse it, but the item id stayed outside the command.
5. Why did review not catch it? Topic fit is a judgement; no check turned the tag into a rule.

## Why nothing caught it

The tag existed (modules/comms-app/serve-comms-app.py `route_chat` title) but no tool read it at post time. The only guard was memory.

## Fix (#4148)

`secretary say #N` refuses a reply to #N while a chat tagged new is in play, unless the user's own words (the `User:` turns, not the receptionist's) contain #N. The refusal names `tools/board add` as the way to open the new card.

- With `--item ID`: only that item is checked.
- Without `--item` (the incident's case): every item with status `given` that is a new-tagged chat is checked, so the same hand-typed say is now refused.
- Only the default speaker is checked. A say with `--as` (the router's sweep, `Ln service`) is not, so the sweep's own PR comments are never refused while a chat item is given.

Test: tests/test_secretary_new_tag_say.sh (A1-A7 cover the automatic check; a mutation that turns it off fails A1, A2, A6).

## Follow-up (#4258): the check missed bare numbers

Symptom: item 9032, the user wrote "work on 1199" and "progress on 1199"; the #4148 check refused a reply on #1199 because `new_tag_fits` matched only `#N`.

Why: the check was written from the incident (a reply on a card the user never named) and tested with `#1199`. The user types on a phone and rarely adds the `#`. Nothing tested the user's real wording.

Fix: a bare number of 3+ digits also names the card when word bounded and not part of a longer number, path, version or id (11990, a/1199/x, v1.1199 do not count). Two digits are too common ("top 12"). Test: tests/test_secretary_bare_issue_number.sh; dropping the bare branch fails B3 and B7.

## Follow-up (#4272): the refusal named a path that was also refused

Symptom: the refusal says to open the issue with `tools/board add` and reply there, but a say on that new card (#4211) was refused the same way, so a new-tagged item could not be answered anywhere.

Why: #4148 and #4258 were tested with replies on old cards (A1-A7, N1-N9); no test followed the refusal's own advice. The check knew only the user's words, never that the card was new.

Fix: the card passes when GitHub's created_at is not before the item's given_at (board add makes the card after the item is given; the secretary asks gh for the date, no new state). No date or an older card: still refused. Tests B1-B4; a mutation turning the branch off fails B1, B2.

Lesson: when an error message tells the user what to do instead, test that path.

## Still open

No sensor yet (tests/pain/uncovered.d/0065). A say that answers a different, non-chat item while a new chat is given is refused too; it passes with `--item ID` for the item it answers.
