# Plan: ... menu on each message (#102)
Status: all built 2026-12-09 (Claude): menu, server, and
edit-noticing in the secretary. Waiting: user tries Edit on the
phone (#102). Menu items agreed on #102.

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

## Noticing edits (built)
- Comments: the since-feed returns comments updated since the
  last collect; created before it = an edit. Queued as kind
  "edit", key comment id + updated_at (each edit once).
- First post: an issue's updated_at also moves on comments and
  labels, so the secretary keeps a body hash per issue and
  queues an edit only when it changes. An issue made before
  this change gets its hash on first sight (that edit is missed).

## Tests
- test_serve_comms_app.sh: edit/delete call the right gh path,
  refuse Claude's message, refuse foreign id, refuse no token.
  Done: E1-E9 (151 pass). Edit from the phone reuses the
  answer box ("Save edit" button), so no popup prompt.
- Break test: drop the other-issue check -> E4 fails. Done.
- Screenshot test: menu opens; the user's comment has exactly
  Copy, Quote, GitHub, Edit, Delete; Claude's has no Edit or
  Delete (tests/take-screenshots.py, CI green).
- Secretary edits: tests/test_secretary.sh E1-E8 (edited
  comment queued once per edit; first-post edit by body hash;
  label change is not an edit). Break tests: key without
  updated_at -> E3 fails; drop hash compare -> E7 fails.

## Sources
- REST issue comments: docs.github.com/en/rest/issues/comments
- Deleted comment leaves an event, text gone:
  docs.github.com/en/communities/moderating-comments-and-
  conversations/managing-disruptive-comments
