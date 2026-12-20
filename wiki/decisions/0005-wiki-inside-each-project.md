# 0005 The wiki lives inside each project repo
<!-- Index: 0005 The wiki lives inside each project repo -->

Date: 2026-12-05. Status: accepted (user's choice).

## Context

Project repos must stay private because a self-hosted runner is attached (anyone who can
open a PR on a public repo could run code on the server). The user wants to share
knowledge later, and to publish a public copy of whole projects so others can set up and
restore their own Claude.

## Options

- **Wiki inside each project repo (chosen).** Code and its decisions change in the same PR.
- Separate knowledge repo. Could be public, but code and decisions can drift apart.

## Decision

Each project keeps its knowledge in `wiki/`. To share, copy out a cleaned public version
(separate repo, no runner attached).

## Consequences

- The no-private-details rule in `wiki/README.md` matters even more: it keeps the copy-out
  simple. A CI check will scan for IPs, emails, and secrets (planned).
- Configuration with real values (hosts, keys) lives outside the repo, in files that are
  never committed, so the public copy works for others by filling in their own values.
