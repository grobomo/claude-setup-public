# Plan (future): secure bulk VPN onboarding (#169)
<!-- Index: Secure bulk VPN onboarding (#169) || future plan -->

Status: parked: future idea (#169), no build planned; needs rule 7 research and a decision record first.

Now: each person makes their own key on their device (QuickStart); the admin only adds the public key. The private key never leaves the device.

Future bulk mode, to keep it as safe:
- Prefer bulk *public-key intake*: people submit public keys (form or issue); a script adds peers in one batch, with a dry-run diff first.
- If the server must generate keys: generate in a tmpfs dir, deliver each config once (one-time link or QR shown once), then shred; never commit or log private keys.
- Each peer gets a name + expiry; audit log of who added/removed which peer (#177).
- Revoke script removes a peer and reloads WireGuard; test it with every batch.
- Rule 7 research + decision record before building.

## Phases (each one worker card, in build order; "built: #N" marks a built step)

The plan is parked (Status), so the planner skips it until the Status says "planned". The phases are in build order for then.

1. Rule 7 research and a decision record: bulk public-key intake versus server-made keys.
2. Public-key intake script: reads submitted keys, prints a dry-run diff, then adds the peers in one batch. Each peer gets a name and an expiry. Tests with a fake `wg`.
3. Revoke script: removes a peer and reloads WireGuard; tested with every batch.
4. Audit log of who added or removed which peer (#177), checked by the same tests.

Not in the list: applying any of it on the real VPN server (needs sudo).
