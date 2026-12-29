# 0064: a chat reply tagged new was posted on an unrelated card
<!-- Index: RCA 0064: chat reply on wrong card (a new-tagged chat answer went to an existing card; secretary say did not know which chat it answered) || fixed by say --item check (#4148, part of #1728) -->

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

`secretary say #N --item ID`: when item ID is a chat tagged new, the say is refused unless the user's own words (the `User:` turns, not the receptionist's) contain #N. The refusal names `tools/board add` as the way to open the new card. Test: tests/test_secretary_new_tag_say.sh.

## Still open

The check runs only when `--item` is given. A say without it is unchanged; a follow-up can make `--item` required while any chat item is open (needs the manager's flow to pass it).
