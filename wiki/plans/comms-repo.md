# Plan: private repo becomes claude-comms (#64)
<!-- Index: Private repo becomes claude-comms (#64) || superseded by three-repos.md -->

Status: superseded 2026-12-07 by [three-repos.md](three-repos.md) (decision 0026). Steps 1-5, 8 were done; kept for history.

## Public chat + CI scrubber: rejected (checked 2026-12-07)
- GitHub's public events feed carries the full comment text: measured,
  `gh api repos/cli/cli/events` -> IssueCommentEvent payload.comment.body
  present (395 chars). GH Archive stores that feed hourly
  (https://www.gharchive.org/). A scrubber runs after posting: too late.
- Edit history can be cleaned (GitHub docs, tracking-changes-in-a-comment),
  but outside copies cannot.
## Proposed instead (on #64)
- "Why" for others: scanned discussion summaries + decision records in
  the public wiki when a private issue closes.
- Project label `project:NAME` on each private issue; secretary uses it,
  asks when missing.
- 2 repos for adopters: public fork + ONE private repo (chat, board,
  heartbeat, configs); claude-setup-personal merged in, then archived.
User's goal (#64): public repo = the setup others copy; personal repo =
private details; this private repo = only talking with Claude, about any
project, so it gets a general name.

## Two repos after the change
| Repo | Holds |
|------|-------|
| claude-code-server-setup (public) | all code + wiki; CI gate |
| claude-comms (private, renamed claude-setup) | issues, board, sudo-audit and heartbeat issues; README, check-heartbeat.yml, this server's configs (from claude-setup-personal, then archived) |

## What the rename touches (checked 2026-12-07)
- Private-only file today: `.github/workflows/check-heartbeat.yml`
  (tools/ship PUBLIC_EXCLUDE). It stays in claude-comms.
- Config files naming the repo: board.env, repos.conf,
  sudo-window.env, heartbeat.env, snapshot.env (~/.config/claude-setup).
- GitHub docs, "Renaming a repository" (checked 2026-12-07,
  https://docs.github.com/en/repositories/creating-and-managing-repositories/renaming-a-repository):
  web (issues, wiki) and git clone/fetch/push are redirected. API calls
  are NOT mentioned, and our tools use the API: the configs MUST be
  updated in the same step. Never create a new repo named claude-setup
  later ("redirects ... will no longer work").
- Wiki mentions like "#8" mean claude-comms issues; in the public copy
  they would point at the public repo. Write `claude-comms#8` from now
  on; fix old ones with a scripted pass.

## Steps (one at a time; check after each)
1. DONE 2026-12-07 (10 open issues labelled project:claude-code-server-setup).
   Secretary: `project:NAME` label on an issue picks the project
   (folder + repo for the work); none = ask the user, never guess.
   Tests + break-it. (Needed in any design: done first.)
2. DONE 2026-12-07 20:52 CST (verified: secretary, board, heartbeat
   send, audit poster). Found: private Actions blocked by billing, so the
   heartbeat CHECK never runs (#46 options posted).
   Rename on GitHub (`gh repo rename`); update the five configs; run
   secretary collect, board list, heartbeat check: all work.
   Details (checked 2026-12-07): board.env REPO, sudo-window.env REPO,
   heartbeat.env HEARTBEAT_REPO, repos.conf line (snapshot.env is step 3).
   Trap: the secretary DB stores the repo name (meta `since:REPO`, items
   and outbox `repo`). Rename those rows in the same step, or the new
   name starts from a fresh baseline and skips anything posted between.
   No ship run in progress while renaming (ship pushes by name).
3. DONE 2026-12-07 21:17 CST (snapshot proven live: commit 67f5b0c, other
   files kept). Configs: claude-setup-personal's server/ + client/ move into
   claude-comms; repoint config-snapshot and send-client-configs;
   check a snapshot lands; archive claude-setup-personal.
4. (Done BEFORE step 3, 2026-12-07: push-folder-to-github.py REPLACES
   the whole tree, so a ship to claude-comms would wipe moved configs.)
   DONE 2026-12-07 (ship 26/26 tests; live push b55a00e public only).
   ship: push code only to the public repo; claude-comms gets README,
   heartbeat workflow and configs, never the code tree.
5. DONE with step 3 (one tree push, bd84945). Remove the old code copy from claude-comms (one commit; history
   keeps it). README: what this repo is, link to the public repo.
6. CHANGED 2026-12-07: no mass rewrite (170 refs in 33 files, some in
   accepted decision records, which are never edited). Instead a note in
   wiki/README.md: issue numbers mean claude-comms. Was: Wiki pass: "#N" -> "claude-comms#N"; check-wiki-links green.
7. Discussion summaries: when a claude-comms issue closes, a short
   scanned summary goes to the public wiki (how: separate step plan).
8. DONE 2026-12-07: README Start here + wiki/howto/two-repos.md.
   Docs: plans/public-repo.md, README "Start here": an adopter makes
   one fork + one private repo; heartbeat set up there.

## Undo
Rename back (`gh repo rename`), unarchive claude-setup-personal,
restore configs from the config snapshot, push the tree with ship.
