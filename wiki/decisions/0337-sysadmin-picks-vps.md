# 0337: the sysadmin agent picks the VPS, the user types only secrets and logins (#4732, part of #1728)
<!-- Index: 0337 Sysadmin picks the VPS || inventory file, no prompt for system values; RCA 0173 -->
Topics: security workers

Status: accepted.

## Context
RCA 0173: a gsu run asked the user for a VPS target and repo path. Those are system facts. A gsu prompt should ask only for what only the user has: a password, a secret, a login.

## Options
- (a) Keep the prompt, explain it better. Rejected: the user still does a machine's job.
- (b) Put the values in the public repo. Rejected: hosts are private (wiki rules).
- (c) A root-readable inventory file, /etc/claude-sysadmin-inventory, with VPS_TARGET=USER@HOST and VPS_REPO=/abs/path, filled by the sysadmin agent. write-deadman-config copies it to /etc/claude-deadman.conf. Chosen.

## Rule for picking the VPS
1. Only hosts the sysadmin agent already reaches over ssh with a key (no new login).
2. Prefer a VPS other than the main host, in another failure domain (deadman must survive the main host dying).
3. Use the first listed in the group peers file (modules/deadman/group-peers.example) that answers; record the choice and date in the inventory as a comment.
4. No fit: the sysadmin agent files a card; the run is held, it never asks the user for a host.

## Why
The user types only secrets and logins. The lint (tools/check-gsu-steps-no-prompt) enforces it; a plan shows a plain summary first.

Undo: revert the PR; the old script prompted.
