# Plan: ... menu on each message (#102)
Status: menu + server built 2026-12-09 (Claude); edit-noticing
in the secretary is the next step. Menu items agreed on #102.

## What
In the issue view (modules/comms-app/serve-comms-app.py), each
message gets a "..." button. Menu:
- Copy text (navigator.clipboard)
- Quote in reply (puts "> text" in the answer box)
- Open in GitHub (issue url + #issuecomment-ID)
- Edit (user's own messages only; the first post too)
- Delete (user's comments only; not the first post, GitHub
  cannot delete it; asks "Delete? Cannot be undone." first)

## Server
- POST api/edit {n, id, body}: PATCH repos/R/issues/comments/ID,
  or PATCH repos/R/issues/N when id == "body".
- POST api/delete {n, id}: DELETE repos/R/issues/comments/ID.
- Both: token check like api/answer; refuse Claude's messages
  (body starts "[claude]"), refuse id not on issue N.

## Noticing edits
Secretary today sees new comments only. Add: compare updated_at
vs created_at on the user's comments; queue an "edited" item once.

## Tests
- test_serve_comms_app.sh: edit/delete call the right gh path,
  refuse Claude's message, refuse foreign id, refuse no token.
  Done: E1-E9 (151 pass). Edit from the phone reuses the
  answer box ("Save edit" button), so no popup prompt.
- Break test: drop the other-issue check -> E4 fails. Done.
- Screenshot test: menu opens (not yet).

## Sources
- REST issue comments: docs.github.com/en/rest/issues/comments
- Deleted comment leaves an event, text gone:
  docs.github.com/en/communities/moderating-comments-and-
  conversations/managing-disruptive-comments
