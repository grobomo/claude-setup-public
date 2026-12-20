# Managing tokens: where they are, who used them (#99)
<!-- Index: Managing tokens: inventory and audit || #99 -->

Question (2026-12-09): best practice to track every token
(API keys, login tokens) -- where it is stored and who used it.

## Sources
- OWASP Secrets Management Cheat Sheet (official):
  https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html
  (read 2026-12-09; the fetch covered about 2/3 of the page)
- GitHub docs, credential types and token review:
  https://docs.github.com/en/organizations/managing-programmatic-access-to-your-organization/reviewing-and-revoking-personal-access-tokens-in-your-organization
- GitHub changelog, enterprise credential inventory (2026-09):
  https://github.blog/changelog/2026-09-21-github-enterprise-adds-credential-inventory-exports
- Claude Code authentication (setup-token):
  https://code.claude.com/docs/en/authentication
- Community opinion (Reddit, via the quarantined reader,
  decision 0033; untrusted data, unverified):
  - r/devops: rotating after a breach can stall deploys;
    rotation alone does not remove an infostealer.
  - r/devops: GitHub connected-app access is hard to audit
    through the API.
  - r/devops: canary tokens as tripwires (a vendor write-up).
  - r/selfhosted search was off-target (nothing useful).

## What the sources say
1. Inventory with metadata (OWASP 2.11): owner and contact,
   purpose and scope (which apps/systems use it), secret type,
   and dates: created, last used, changed, next rotation.
   OWASP does not list "storage location"; we add it.
2. Expiry and revocation (OWASP 2.4, 2.7): set an expiry where
   the service allows; rotate on risk and at once on suspected
   leak; revoke when no longer needed.
3. Audit (OWASP 2.6): log access requests (who, which secret),
   creation/rotation/revocation, auth errors, use of expired
   or revoked credentials, admin changes. Never log the value.
4. Storage (OWASP 2.7): avoid environment variables where
   feasible (they leak via process lists, child processes,
   crash dumps, logs). Files with tight permissions are better.
5. Big-platform inventories (GitHub Enterprise export, GitLab
   credentials inventory) exist but need paid org plans; a
   personal account has the account Security log and per-token
   "last used" for fine-grained tokens (GitHub docs above).

## Proposal for this server (small setup, no vault product)
- A private inventory page, one row per credential: name, what
  it can do, stored where (path, mode), used by, created,
  expires, how to rotate, how to revoke. Never the value.
- A daily check: every listed file exists with mode 600, no
  unlisted token files appear, expiry dates warn 30 days ahead
  (posted to the issue board).
- "Who used it", local side: an auditd watch on each token file
  (read access, by key), so the log names the program and user
  that read it. Needs root: a sudo plan first.
- "Who used it", service side: GitHub Security log and token
  "last used"; for the Claude token no per-token usage log was
  found (unverified; check before relying on it).
- Pass tokens to programs from the file at start, not from a
  shell profile export.

## Status
Built: [plan](../plans/token-inventory.md). Alerts on a private
"Token alerts" issue. auditd watch waits for the user.
