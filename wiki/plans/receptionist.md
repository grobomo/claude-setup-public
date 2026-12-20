# Plan: sketch pad + receptionist chat in the web app (#80)
<!-- Index: Sketch pad + receptionist chat (#80) -->

Status: done 2026-12-08 (user, #80). Steps 1 (sketch), 2 (/chat) and 3 (routing) built and tested; the open security screen is built, see receptionist-screen.md.

## Ask (user, #80)
"draw like Microsoft paint in a special page of the web app, and
whatever picture I draw will be sent to secretary" ... "a chat box ...
for when I have a quick question" ... "call it receptionist ... route
me to the secretary when I start discussing an issue. Otherwise chats
just stay in chat logs ... haiku level simple chat with the ability to
read the wiki and answer questions about the project".

## Steps
1. Sketch page (/sketch): canvas, finger drawing, pen sizes, a few
   colors, eraser, undo, clear. "Send" posts the PNG to the app; the app
   stores it in the private repo (images/sketch-<time>.png) and queues
   a secretary item with the link. Checked 2026-12-08: the issue
   comment API takes only a text `body`; the contents API takes base64
   files (docs.github.com/en/rest/issues/comments, .../repos/contents).
   DONE 2026-12-08 19:30 CST: tests K1-K7 + secretary 29-31; live
   end-to-end over WireGuard (test file removed after).
2. Receptionist (/chat): one chat box. Backend: Claude Code with the
   Haiku model, non-interactive, read-only tools (read/search the wiki
   and the open-issue list), no write tools, no shell. Every chat saved
   to a log (`~/.local/state/claude-setup/receptionist-chats.jsonl`,
   private). Exact CLI flags from the Claude Code
   docs before building (not from memory).
   Flags (code.claude.com/docs/en/cli-reference + /headless, checked
   2026-12-08; CLI 2.1.332 has them):
   `claude -p Q --restricted --model haiku --tools "Read,Grep,Glob"
   --disallowedTools "mcp__*" --strict-mcp-config --permission-mode
   dontAsk --max-turns 6 --output-format json`
   - Update 2026-12-09: `--no-session-persistence` was dropped so a
     follow-up can `--resume` the session. Claude Code then keeps it
     under `~/.claude/projects/` (folder named after the working
     folder), which the backup plan already covers.
   - `--tools` sets the AVAILABLE tools (`--allowedTools` only skips
     prompts). `--restricted` ignores user/project settings (none of
     our hooks run) and keeps file tools inside the working folder.
   - `--bare` is out: it needs an API key (we use the OAuth login).
   - Run from a folder holding only the wiki copy + an issue list.
   Trial 2026-12-08 19:40 CST (scratch folder): answered from the file;
   asked to write a file and run `id`, it could not (only Glob, Grep,
   Read); no file made. Peak RAM 129 MB, 27 s, ~24k tokens (mostly
   cache), est. $0.0012, model claude-haiku-5-5. Run it in a capped
   scope (`systemd-run --user --scope -p MemoryMax=250M`) so an
   out-of-memory kills the receptionist, not the main Claude (this
   server: 452 MB RAM).
   DONE 2026-12-08 20:10 CST: /chat live; tests C1-C10 (fake claude;
   breaking the flags fails C5); live: answered with file names, the
   follow-up resumed the session (15.6k then 9.6k tokens).
3. Routing (user, #80, 2026-12-08: no question to the user, silent):
   the receptionist NEVER writes to GitHub. When a chat is about an
   issue it tags it (#N + one-line why) and drops the transcript into
   the secretary queue. Claude checks the tag, then posts the
   transcript on that issue (or the right one). Why this middle way:
   a wrong Haiku guess or a prompt-injected chat never reaches GitHub
   unreviewed.
   DONE 2026-12-08 20:00 CST: tests Q1-Q6 (breaking it fails Q3, Q4,
   Q6); live: a sketch-page request was tagged #80 and queued.
   Open (user, #80): a security screen before the hand-over
   (prompt-injection check); research first.

## Limits and costs
- Haiku counts toward the user's Claude usage limit: log tokens per
  chat; show them on the usage page (#72).
- Reachable only over WireGuard (same app, same token + origin checks).

## Tests (before building)
Canvas sends a PNG and nothing else (type + size limit); chat backend
cannot write files or run commands (prove with a prompt that asks it
to); a routed chat lands in the queue, not on GitHub.
