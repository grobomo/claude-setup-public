# Plan (future): secure bulk VPN onboarding (#169)

Status: parked: future idea (#169), no build planned; needs rule 7 research and a decision record first.

Now: each person makes their own key on their device (QuickStart); the admin only adds the public key. The private key never leaves the device.

Future bulk mode, to keep it as safe:
- Prefer bulk *public-key intake*: people submit public keys (form or issue); a script adds peers in one batch, with a dry-run diff first.
- If the server must generate keys: generate in a tmpfs dir, deliver each config once (one-time link or QR shown once), then shred; never commit or log private keys.
- Each peer gets a name + expiry; audit log of who added/removed which peer (#177).
- Revoke script removes a peer and reloads WireGuard; test it with every batch.
- Rule 7 research + decision record before building.
