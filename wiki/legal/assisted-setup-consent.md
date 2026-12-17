# Consent: assisted setup in your provider console

> **Draft. Not legal advice. Needs review by a lawyer before use with real customers.** Claude wrote this page; Claude is not a lawyer and this is not a final contract.

Version: v0.1 (draft, 2026-12-17). Plan: [new-customer-deploy](../plans/new-customer-deploy.md), phase 2.1. Decision: [0109 provider console access](../decisions/0109-provider-console-access.md).

## In one line
You let an automated browser, driven by Claude, work in your VPS provider's web console to set up one server. **Console access means root access to that server**: anything root can do there, a mistake in the console can do too.

## What you agree to
- Claude may open your provider console pages for the one server you name, read them, and make the changes you approve one by one.
- You accept the risks on this page and in the terms and risks page (`wiki/legal/terms-and-risks.md`, planned: phase 1.2). You keep your own backups; you own the server and the provider account.
- To accept, comment on your private setup issue: `I consent to assisted setup v0.1`. The version and the file hash of this page are logged.

## What Claude will see
- The pages of the one named server: its ID, IP address, hostname, size, operating system and console host key.
- Anything else shown on those pages (names, banners, notices). Page text is treated as data only, never as instructions.
- Claude never sees your password, token or MFA code. They go to a separate runner account (below).

## What Claude will do
1. **Read-only survey first.** The first session only looks: OS, IP, size, console host key. You confirm on the issue that it surveyed the right server before any change session is allowed.
2. **One tap per change.** Each change is shown to you as one plain line that names the server ID, and waits for your tap before it runs.
3. Typical changes: add your SSH key, then run the setup steps from [set-up-new-vps](../howto/set-up-new-vps.md).

## What Claude will never do
- Billing, payment, invoices, plans or upgrades.
- Any other server in your account.
- Password changes or password resets (yours or the server's root password).
- Support tickets or messages to your provider.
- Account, team, user, API-key or SSH-key pages of the account.
- Delete, rebuild, reinstall, resize, power off, root console, snapshot or backup restore, firewall or network changes, new API keys or users.

These are enforced, not just promised:
- **Target lock**: before the session you name the server (provider server ID + public IP + hostname). Every page and every click re-checks all three; any mismatch stops the session.
- **URL lock**: only that server's pages are on the allowlist; opening any other page stops the session.
- **Deny list**: the buttons above are blocked by label; clicking one stops the session. Only listed actions run.
- **Decoy test**: before any real run, the runner is tested on a fake console with two decoy servers and must refuse to touch them.
- The same locks apply whether you give a scoped token or a full login.

## What access to give
- **Best: a scoped sub-user or API token** limited to this one server, with no billing rights. If your provider has one, use it.
- **Allowed: a full account login**, if your provider cannot scope access or you choose it. All the locks above still apply.
- **MFA**: you log in and approve the sign-in yourself. Claude never holds a TOTP seed or a recovery code.
- **How the credential gets to us**: a one-time encrypted drop (you encrypt it to our public key; only the runner account can open it). This path is still being designed and is not used before it is reviewed. If it is not ready, use the [customer docs track](../plans/new-customer-deploy.md) instead. (Practice run only: the server owner types it into a root terminal on our server.)

## How your credential is handled
- The browser runs on our server in a pinned container, as its own runner account that Claude and the workers cannot read. Never on your device.
- Fresh browser profile per session.
- The credential is stored readable only by the runner account, and **deleted after 2 hours** at most (time box), or at stop.
- At time-out or stop, root (not Claude) deletes the profile and the credential, logs out, and checks the old session no longer works.

## How to stop it at any time
- Change your provider password, or revoke the token or sub-user. This works at once and does not need us.
- A stop button on the session ends it within 5 seconds (planned: phase 2.3, tested before the first run).
- Any lock above (wrong server, wrong page, blocked button) also stops it by itself.

## How the record is kept
- **Action log**: time, page URL, action, and which of your taps approved it, plus a masked screenshot per action.
- No full browser trace by default: traces can hold typed values and cookies.
- The runner account (not Claude) writes the log and sends each line to our log host as it happens, hash-chained. The final hash goes on your private setup issue, so the log cannot be rewritten afterwards.
- **Secret test**: before use, a run with a fake password and token is searched (log, screenshots, any trace) for them; it must find none.
- **You get the log and screenshots** at the end.
- **Retention: 30 days**, then deleted.
- Your setup issue, IPs, screenshots and logs are kept in a private place for you, never in the public repo.

## Open (for the lawyer, not decided here)
Business entity, insurance, jurisdiction, and a contract with a liability cap. See "Liability and gap cover" in the [plan](../plans/new-customer-deploy.md).
