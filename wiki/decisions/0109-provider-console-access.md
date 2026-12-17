# 0109: provider console access for assisted setup

Status: proposed (manager decision, card #1204, from #1199). The credential path is a security boundary: it needs the user's yes before any real credential goes in.

## Context
Track 2 of [new-customer-deploy](../plans/new-customer-deploy.md) lets Claude work in a customer's VPS provider console. The user will give full access to their own provider account for the practice run (#1199) and wants it generic for any provider, with safeguards so the wrong server is never touched and nothing is clicked by accident.

## Options
1. Scoped provider sub-user or API token limited to one server, no billing.
2. Full provider account login, with locks in the runner.
3. No console access: the customer follows Track 1 docs only.

## Choice
1 is recommended to every customer and tried first. 2 is allowed when the provider has no scoped role or the customer chooses it, only with the full-access locks in the plan's phase 2.2: target lock (server ID + IP + hostname on every page and action), URL lock, wide deny list, read-only survey session first with the customer's confirmation, one tap per change, and a passing decoy test (#1205) before the first real run. 3 is the fallback for any provider without a tested profile.

Credential path:
- Practice run: the user enters the login through gsu (root terminal), stored 0600 for a user Claude cannot read, deleted after 2 h by root.
- Real customers: a one-time encrypted drop (customer encrypts to our public key; only the runner user can decrypt). Designed and reviewed on a later card; not used before then.
- MFA: Claude never holds a TOTP seed or recovery code; the customer approves the sign-in.

## Why
- Least privilege (option 1) limits a mistake to one server; vendors and practitioners both prefer named, scoped, time-limited access (community notes in the plan).
- Full access is what the user offered and some providers cannot scope; the locks make "wrong server" and "wrong button" stop the session instead of relying on care.
- The browser runs on our server in the pinned container, as its own user, so Claude never sees the credential and the audit log cannot be rewritten by Claude.
