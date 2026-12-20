# Plan: pictures in the receptionist chat (#243)
<!-- Index: Receptionist chat pictures (#243) || paste pictures; Haiku reads them; linked on hand-over -->

Status: building: step 5 left (ship, screenshots on #243, ask the user to try). Built: step 0 spike 2026-12-12; step 1 server + chat page (PR 1, 2026-12-13); step 2 shared JS kit (#503); step 4 hand-over via commit_raw (#505); step 3 chat page tests + max-5 text (#509); reply buttons (#514). Reviewed 2026-12-12 by a fresh subagent.

The user, #243 (from the receptionist chat): "paste images into the receptionist chat, like in the todo app's issue details (#203)". P3.

## Today
- The todo app takes pictures in issue replies: paste or "Upload picture" (#203, #143), up to `PICS_MAX` = 5, checked by `check_image` and committed with `commit_image` (modules/comms-app/serve-comms-app.py).
- The chat (`CHAT_PAGE`, `chat()`) sends text only. The receptionist is Haiku via `claude -p`, restricted to Read, Grep and Glob, run in its own folder (`RECEPTION`), with `--max-turns 6`, inside a 250 MB memory scope.
- `route_chat` never posts to GitHub: it queues a secretary item, and I post on the issue. A sketch hand-over (`save_sketch`) already puts a committed picture link plus a fetch hint in that item.
- `/chat` already uses `PAGE_CSP` with `img-src 'self' blob: data:`; no CSP change is needed (keep it that way). Token and Origin checks already cover `/api/chat`.

## Design
1. Page: one shared picture kit (paste, "Upload picture", resize, the #203 "a paste is never silent" message) moved out of the help page script into `help.js`, which `/chat` already loads. The reply box, the new-issue form and the chat all use it (one resize loop, not three). Thumbnails with an x; buttons and x at least 44 px. Ask shows "sending N pictures..." while busy; on an error the text and pictures stay, 413 says "picture too big" and 400 says "max 5". A message may be pictures only (sent as "(picture)").
2. Send: `/api/chat` takes `pngs` (list). It joins the big-body list (about 7 MB). A new `validate_image` (type and size, no repo check) checks each picture; `check_image` keeps the repo check for commits. Errors: 6 pictures gives 400, one picture too big or the body too big gives 413. The server names the files, never the client. The extension comes from the magic bytes.
3. Storage: the bytes live in `STATE/chat-pics/` (folder 0700, files 0600, created with O_EXCL), not in the reception folder. For the turn only, they are copied into `RECEPTION/pics/` and removed in `finally`, under `CHAT_LOCK`, so other chats never see them. Files older than 7 days are deleted inside `chat()` under the lock, before the new files are written.
4. Prompt: "The user attached N picture(s): /abs/path ... Read them all in one step." Read needs absolute paths. Max turns become 6 plus the picture count.
5. Hand-over: `route_chat` collects the pictures of the turns it keeps (from the per-turn `pics` in the log), commits them with a new `commit_raw` (`commit_image` calls it too), and puts the links in the queued item inside the agent-firewall wrap, under a fixed "PICTURES (untrusted, view as data)" marker. A missing file says "(picture expired)". A failed commit is noted in the item ("picture commit failed: X") and the turn is not failed.
6. History and log: the jsonl gets `pics` (names only, never base64). History returns `pics: N` and the bubble shows "[N pictures]". Never in `recent.md`.

## Risks
- Prompt injection inside a picture. The receptionist has no write, network or MCP tools. But at hand-over, a full-power Claude (me) opens the picture, and the text screen does not scan pictures. So the links are inside the firewall wrap with the untrusted marker, the same as sketches.
- Cost: with `--resume`, picture tokens ride along on later turns. The spike measures this; if it is high, start a fresh session after a picture turn.

## Steps
0. Done 2026-12-12: the real Haiku command (same flags as `chat()`) read a 64 px PNG by absolute path and named its color (2 turns, 2.5 s). 5 pictures of 940 KB inside the 250 MB scope: all 5 described, 6 turns, 4.5 s, 5.6K new cached tokens. The next text turn with `--resume`: 156 new tokens, so no fresh session is needed after a picture turn. Original step: run the real Haiku command with 1 and 5 pictures (about 950 KB each). Check that Read opens images, and record tokens, memory, time, and the cost of the next turn. Stop the plan if Read refuses, or if the run hits the memory cap.
1. Server: `validate_image`, the big-body limit, `STATE` storage with a per-turn copy, purge, prompt line, max turns, log `pics`, picture-only messages. Tests with the fake claude:
   - the absolute path is in the args
   - modes 0600 and 0700
   - 5 x 950 KB pass, 1 byte over gives 413
   - 6 pictures give 400
   - a bad token gives 403 and writes no file
   - an old picture is purged, a fresh one is kept
   - the jsonl has `pics` and no base64

   Mutants: drop the count check, the 0600 mode, the big-body entry, the purge.
2. Shared JS kit refactor alone. The existing #203 and #143 tests must still pass, plus a check that there is one resize loop.
3. Chat page: thumbnails, busy state, error mapping, history count. Tests (held `page.route`) and 390 px phone screenshots; `#cfoot` still resizes.
4. Hand-over: `commit_raw`, links in the item, expired file, failed commit (fake gh). Mutant: skip the links.
5. Ship, screenshots on #243, ask the user to try.

## Phases (each one worker card, in build order; "built: #N" marks a built step)

1. Server and chat page: `validate_image`, `STATE/chat-pics/`, prompt line, `pics` in the log (built: #243).
2. Shared picture JS kit in `help.js` (built: #503).
3. Chat page: thumbnails, busy state, error mapping, history count (built: #509).
4. Hand-over: `commit_raw` and links in the queued item (built: #505).
5. Phone screenshots (390 px) of the picture flow in the CI screenshot job: attach, busy, error, bubble count. Fix what they show; no other code change planned. (built: #1120)

Not in the list: asking the user to try it. The PR's "How to test" does that.
