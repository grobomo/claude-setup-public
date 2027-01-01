# 0330: a second manager shares one state with a claim and lease per item
<!-- Index: 0330 Second manager: claim and lanes || #4698 -->
Topics: workers board-and-github

Status: accepted. Plan: [second-manager.md](../plans/second-manager.md).

## Context
The user asked for claude2 as a manager, a clone with the same hooks and memories, if it is clear who does what. The inbox db and handoff live in the manager's home; memory is not in git; nothing stops two managers acting on one item (#4698, #1728).

## Options
- A: clone the manager state to claude2. Forks the truth; double answers.
- B (chosen): one shared state dir (setgid group), a claim with a lease per item (atomic SQLite transaction), lanes in a config file.
- C: claims as GitHub labels or comments. Spends the GraphQL budget that is already hit (dl-415d177e).
- D: a claim service on a socket. More to run and monitor for one host.

## Choice
B. It needs no new service, is atomic on one host, and shows who holds what. Cross-host uses the hub lease later.

## Why
The claim is the top fix found in the community threads, and it is the smallest thing that makes "who does what" a fact, not a habit. Lanes stay in a file the user can read. Rights for claude2 go through a Pending approval card, not a worker.

## Undo
Set all lanes to the manager; remove the group dir. Nothing else changes.
