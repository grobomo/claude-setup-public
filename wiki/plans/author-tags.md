# Plan: author tags on issues and comments (#190)
<!-- Index: Author tags on issues and comments (#190) || live -->

Status: done 2026-12-11 (tags built, #190; user2-approval security follow-up tracked on #169 and #177, not part of this plan).

Ask (user, #190): show who wrote each issue and comment in the details view (not the list). Today all are user1; later user2 may post. Suggested: prepend `[user1]` / `[user2]`.

## Facts
- The comms app posts every comment and issue through one GitHub account, so GitHub's author field cannot tell people apart. The server must add the tag.
- The app already marks Claude's messages by a leading `[claude]` and refuses user text that starts with it (`is_claude`, serve-comms-app.py).

## Design
1. Who is posting: the client's VPN address. A private, untracked map `COMMS_PEOPLE="ADDR=user1 ADDR=user2"` (env or `~/.config/claude-setup/comms-people.env`).
   - No map set: everyone is `user1` (today's setup).
   - Map set, address not in it: `guest`.
2. Posting (comment, new issue, picture comment): the server prepends `[name] `. The person cannot choose it: `[user2] [user1] hi` still reads as user2 (first tag wins).
3. Reading: the issue API returns `author` per item: `claude`, the leading tag, or `user1` for old untagged text. The tag is cut from the shown text and shown as a small label before the time, in the details view only.
4. Not changed: the list view; the secretary (it still gets every non-Claude comment).

## Security follow-up (not in this change)
Once user2 can post, an answer from user2 must not count as the owner's "yes" (sudo, purchases). The secretary should pass the author on, and approvals should need `user1`. Track on #169 / #177.

## Tests
- Post from a mapped / unmapped / no-map address -> body starts `[user1] `, `[guest] `, `[user1] `.
- Typed `[user1]` by user2 -> `[user2] [user1] ...`, shown as user2.
- API: author for claude, tagged, untagged-old; tag cut from body.
- Mutants: drop the prefix; trust a typed tag.

## Undo
Revert the module; tags already posted stay as plain text.
