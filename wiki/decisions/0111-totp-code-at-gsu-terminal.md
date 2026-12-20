# 0111: TOTP code is typed at the gsu root terminal; no push yet (#249)
<!-- Index: 0111 TOTP code at the gsu terminal, no push yet -->

Status: accepted (manager, 2026-12-17; decision 0069: manager decides)

## Context
Part 2 of [the TOTP plan](../plans/totp-approval.md) is installed (gsu run 20261217-191846). Open 1 (push channel) and Open 2 (where the code is typed) were waiting on the user; under #559 the manager decides them.

## Options
- Code entry: (a) gsu root terminal prompt, (b) root-owned web form on the VPN.
- Push: (a) none for now, (b) ntfy, (c) web push.

## Choice
- Code entry: (a) the gsu root terminal, as a plan line `gsu-totp TEXT` (card #1241).
- Push: (a) none for now. The user already opens gsu for every boundary change, so the prompt is where they are looking.

## Why
- (a) adds no new network listener and no new code that holds the secret outside root; a web form is a new attack surface for a single user.
- The user types root commands from the phone already (gsu); a second app or channel adds steps.
- Push can be added later through the existing `/etc/claude-approve/notify` hook without changing the code path.
- Open 3 (secret backup) stays the user's own choice in their authenticator app; Open 4 (clock) is covered by chrony.
