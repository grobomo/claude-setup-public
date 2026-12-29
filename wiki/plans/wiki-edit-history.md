# Plan: wiki edit history with comments (#3987, part of #1728)
<!-- Index: Wiki edit history plan || History link, who/when list, comments per edit -->

Status: planned. Build waits: #3978 holds modules/comms-app/serve-comms-app.py. Store choice: decision 0272.

Goal: like Wikipedia, each wiki page has a History link listing who changed it and when, with comments under each edit.

## Data
- List: `git log --follow --format=... -- wiki/PAGE.md`.
- Worker name: the first `Co-Authored-By:` trailer (never the git author or the owner account). No trailer: show "manual".
- Time: Central time. Title: commit subject. Card: first `#N` in the subject. Diff link: to the commit.
- Comments: `wiki/comments/PAGE.jsonl` (decision 0272), shown under their edit.

## Phases
1. History data module: `modules/wiki-viewer/wiki_history.py` (git log parse, trailer parse, comment join) and `modules/wiki-viewer/tests/test_wiki_history.sh` (temp git repo, 2 commits, right worker and time, comment under its edit; mutation: dropping the trailer parse fails).
2. Static viewer: History link and page in `modules/wiki-viewer/render-wiki-as-html.py`, `wiki.css`, `wiki.js`. Comments at 390 px, no sideways scroll (test with the CSS rules, ux-principles check).
3. comms-app: `/wiki/PAGE/history` route in `modules/comms-app/serve-comms-app.py` (after #3978 merges), reusing PR 1.
4. Add-comment: append a line to the comments file via a card or PR (no direct web write until approvals exist). Tool: `tools/add-wiki-edit-comment`.
5. Howto: `wiki/howto/wiki-edit-history.md`.

Each PR is small and independent after PR 1.
