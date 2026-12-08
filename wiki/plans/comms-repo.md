# Plan: private repo becomes claude-comms (#64)

Status: ON HOLD (2026-12-07 ~20:15 CST). The user OK'd the name, then
asked whether public chat with a CI scrubber is better. Do NOT rename
until the user answers on #64: 2 repos or 3, and the private repo's name.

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

## Three repos after the change
| Repo | Holds |
|------|-------|
| claude-code-server-setup (public) | all code + wiki; CI gate |
| claude-setup-personal (private) | this server's configs |
| claude-comms (private, renamed claude-setup) | issues, board, sudo-audit and heartbeat issues; README + check-heartbeat.yml only |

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
1. Rename on GitHub (`gh repo rename`); update the five configs; run
   secretary collect, board list, heartbeat check: all work.
2. ship: push only to the public repo; the comms repo gets its README +
   heartbeat workflow from a small folder (not the whole tree).
3. Remove the old code copy from claude-comms (one commit; history
   keeps it). README: what this repo is, link to the public repo.
4. Wiki pass: "#N" -> "claude-comms#N"; check-wiki-links green.
5. Docs: plans/public-repo.md three-repo table, README "Start here":
   new users make their own private comms repo too.

## Undo
Rename back (`gh repo rename`), restore configs from the config
snapshot, push the tree again with ship.
