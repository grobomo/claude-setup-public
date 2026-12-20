# 0026: three repos: setup public, setup private, comms
<!-- Index: 0026 Three repos: setup public, setup private, comms || (#64) -->

Date: 2026-12-07. Status: accepted (user, #64: "3 repos is better ...
cleaner and more intuitive separation. Please document this and build
it"). Supersedes [0025](0025-two-repos-public-and-claude-comms.md).

## Context
0025 merged talk, board, configs and heartbeat into one private repo.
The user prefers the server setup (code, configs, heartbeat) apart from
talk, which will also cover projects other than the server setup.

## Choice
| Repo | Visibility | Holds |
|---|---|---|
| claude-setup-public | public | all code, tests, wiki; CI; heartbeat check + heartbeat issue (free CI) |
| claude-setup-private | private | this server's configs (server/, client/), sudo-window audit records |
| claude-comms | private | talk with Claude (issues, any project), the board |

Names: claude-setup-public = claude-code-server-setup renamed;
claude-setup-private = claude-setup-personal unarchived and renamed;
claude-comms keeps its issues. Issues in claude-comms carry
`project:NAME` (e.g. project:claude-setup-public).

## Why
Each repo has one job, named after it; an adopter forks the public repo,
makes the private setup repo for configs, and a comms repo if they talk
to Claude through issues. The heartbeat is public (user, #46): it holds
only times, disk use and queue health; free CI runs the check there.
Kept from 0025: public chat stays rejected (posts are copied at once),
project labels, OWNER-only input.
