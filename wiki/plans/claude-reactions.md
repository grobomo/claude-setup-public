# Plan: Claude reacts to the user's comments (#195)
<!-- Index: Secretary: Claude reacts to the user's comments (#195) -->

Status: done 2026-12-11 (tools/secretary react + tests/test_secretary_react.sh, #195).

Ask (user, #195): "Feel free to give me a thumbs up or whatever reaction you feel is appropriate."

## Facts (checked 2026-12-11)
- GitHub REST: `POST /repos/R/issues/comments/ID/reactions` (a comment) and `POST /repos/R/issues/N/reactions` (the issue's first post). Allowed `content`: +1, -1, laugh, confused, heart, hooray, rocket, eyes. Source: https://docs.github.com/en/rest/reactions/reactions
- The secretary already stores the source per item: `gh_key` is `comment:ID`, `edit:comment:ID:...`, `issue:ID` or `edit:issue:...`, with the issue number in `issue`.

## Design
1. New command `tools/secretary react ITEM EMOJI`. It maps the item to its comment (or its issue for a first post) and posts the reaction.
2. Only the 8 GitHub names are accepted; anything else exits 2 with the list.
3. Items with no GitHub source (local items, reactions, runs) exit 1 "nothing to react to".
4. A failed post prints the error and exits 1; the item is not touched (a reaction is a nicety, not a reply).
5. `next` shows a one-line hint with the react command for comment and issue items.
6. When to use it (my habit, in CLAUDE-facing docs): +1 for a yes or an answer, hooray for "it works", heart for praise, eyes when picking up a long task.

## Tests
- comment item -> POST to issues/comments/ID/reactions with content=+1.
- edit:comment item -> same comment ID.
- issue item -> POST to issues/N/reactions.
- bad emoji -> exit 2, no call.
- local item -> exit 1, no call.
- next: the hint names react for comment items only.
- Mutants: issue item uses the comment path; emoji check removed.

## Install / Undo
Code only (tools/secretary, tests/test_secretary_react.sh). Undo: revert the commit.
