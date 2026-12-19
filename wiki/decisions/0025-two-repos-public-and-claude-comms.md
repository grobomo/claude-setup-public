# 0025: two repos: public setup + one private claude-comms
<!-- Index: 0025 Two repos: public setup + private claude-comms || (#64) -- superseded by 0026 -->

Date: 2026-12-07. Status: SUPERSEDED by [0026](0026-three-repos-public-private-comms.md). Was: accepted (Claude decided, easy to undo; the
user named the private repo "claude comms" on #64 and asked that the
system be easy for others to adopt).

## Context
Three repos today: claude-code-server-setup (public code), claude-setup
(private: issues, board, heartbeat, a full code copy) and
claude-setup-personal (private: this server's configs). The user asked
on #64 for: chat kept useful, decisions visible to others, fewer
wrong-repo mistakes, heartbeat part of everyone's setup.

## Options
1. Chat in public issues + CI scrubber. Rejected: posts are copied at
   once (public events feed has the full text, measured; GH Archive
   stores it hourly). See plans/comms-repo.md.
2. Three repos: public + comms + personal.
3. Two repos: public + ONE private repo (chat, board, heartbeat issues,
   configs).

## Choice
3. The private repo is claude-setup renamed to claude-comms;
claude-setup-personal's files move into it, then that repo is archived.

## Why
An adopter makes one fork and one private repo: the least to learn.
Issues, board and audits stay where they are (rename keeps them; no
issue transfers, no broken issue numbers). Undo: rename back, unarchive
the personal repo, restore configs from the snapshot.
