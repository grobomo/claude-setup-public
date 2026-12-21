# Plan: deploy claude-setup for a new customer (#1201, from #1199)
<!-- Index: New-customer deploy (#1201) || reviewed; track 1 customer docs + terms, track 2 assisted console with audit -->

Status: reviewed by a fresh subagent (10 fixes folded in); building.

Two new VPSes (VPS A and VPS B) are used to practise the whole customer path, in two ways:
- Track 1 (VPS A): the customer does it alone from written docs.
- Track 2 (VPS B): the customer lets Claude work in their provider's web console, with consent, limits and a full audit trail.

Customer data never goes in the public repo: setup issues, acceptance records, IPs, screenshots and audit logs live in a private place per customer (the private wiki for this practice run).

Track 1 is not fully "alone": some set-up-new-vps steps run a Claude. The guide says it is the customer's own Claude on the customer's server. Customer servers never join our fleet (no `FLEET_INVENTORY` entry, no admin key, no log forwarding to our log host) unless the customer asks in writing.

The provider is not named in the repo. Docs say "your provider" and give provider-specific notes in a separate appendix per provider.

## What exists already
- [set-up-new-vps](../howto/set-up-new-vps.md): key first, first contact, vps-builder (Ansible) dry run then real run, CIS scan before and after.
- [deploy-to-many-vpses](../howto/deploy-to-many-vpses.md): fleet deploy, approval tap, host keys pinned.
- A pinned headless-browser container (`localhost/claude-browser`, [browser-tar-env](../howto/browser-tar-env.md)) and Playwright 1.65.3, already vetted ([dependencies](../inventory/dependencies.md)).

## Track 1: customer docs (VPS A)
Phase 1.1 -- "Start here" guide, `wiki/howto/customer-quickstart.md`. Written for a stranger on a phone:
- What you get, what it costs (VPS size, Claude plan), what it can and cannot do.
- Before you start: the terms-and-risks page (phase 1.2) and the checklist (account, VPS, GitHub account, phone ssh app).
- Steps, each one: what to type (38 columns), what it does in one line, how to check it worked, how to undo it.
- Where to get help, and how to remove everything (uninstall section, tested).
- Reuses set-up-new-vps; does not copy it (links, so there is one source of truth).
- Done: a worker reads it on a 38-column view, every command passes `awk 'length>38'`, and every step has check + undo lines (test script greps for them).

Phase 1.2 -- terms and risks, `wiki/legal/terms-and-risks.md`:
- Plain words: what the software does as root, what data leaves the server (GitHub, Anthropic API, log forwarding), who can see it.
- No warranty, use at own risk, customer keeps backups, customer owns the VPS and accounts.
- Header on the page: "Draft. Not legal advice. Needs review by a lawyer before use with real customers." Claude is not a lawyer and must not present it as final.
- Acceptance is recorded: the customer comments "I accept terms vN" on their setup issue; the version and file hash are logged (private).
- Done: the page exists with the draft header, a version line, and every data flow listed in the quickstart appears here (test greps).

Phase 1.3 -- dry run by the user on VPS A. The user follows the guide exactly. Every stuck point is one comment on the setup issue; each becomes a fix card. Done when one full pass needs no help, and the uninstall section leaves no unit, user or file behind (checked with a before/after file list).

Phase 1.4 -- second pass in a container matrix (AlmaLinux 10, Debian 12) by a worker, following only the guide text, to catch steps that only work on our server (rule 8). Done: CI job runs every command block in order on both images and passes.

## Track 2: assisted console setup (VPS B)
Phase 2.1 -- consent page, `wiki/legal/assisted-setup-consent.md` (same draft-not-legal-advice header): what Claude will see and do, what it will never do (billing, other servers, password changes, support tickets), how to stop it at any time, how the record is kept. It says plainly: console access means root access to that server. Done: draft header present and each item of phase 2.2/2.3 named on it.

Phase 2.2 -- access design (decision record first, security boundary: needs the user's yes):
- Least privilege: the customer makes a separate provider sub-user or API token limited to this one server, no billing. Prefer a scoped API token over a web login where the provider has one. If the provider has no such role, the plan says so and falls back to Track 1 for that step.
- Any provider (user, #1199): the steps are generic. The runner reads a per-provider profile (console URL patterns for "this server's pages", deny-list labels, where the server ID and IP show), kept in the provider appendix. A provider without a profile gets a read-only survey only, until one is written and tested on the fake console.
- Full account access (root of the provider account, which the user will do for this practice run) is allowed. The locks below apply in every mode, scoped token or full login (user, #1199: "act as if we have root access always"):
  - Target lock: before the session the customer names the server (provider server ID + public IP + hostname). Every page and every action re-checks all three on screen; any mismatch stops the session.
  - URL lock: account, billing, API-key, SSH-key, user/team and any other server's pages are off the allowlist; opening one stops the session (not just a warning).
  - Deny list is wider: delete, rebuild, reinstall, resize, power off, reset password, root console, snapshots/backups restore, firewall or network changes, new API keys or users.
  - The first session is the read-only survey only; the customer confirms on the issue that it surveyed the right server before any change session is allowed.
  - Each change: one plain line naming the server ID, waits for the customer's tap.
  - Before every click: re-check the target lock and that the element is the one named in the approved line; any doubt stops.
  - The runner is first tested on the fake console with two decoy servers (#1205): it must refuse to touch the decoys.
- MFA: Claude never holds a TOTP seed or recovery code. The customer logs in and approves the sign-in themselves (or uses the scoped token). Check the provider's terms on automated logins before the first run.
- Blocked actions: even on allowed pages, a sub-user can rebuild, reinstall, delete, reset or show the root password, or open a root console. Those buttons are on a deny list (by element/label); clicking one stops the session. Only listed actions run.
- Customer credential path: a real customer cannot run gsu. Design a one-time encrypted drop (customer encrypts to our public key, file read only by the runner user). For this practice run the user uses gsu.
- Credentials go in only through gsu (root terminal, never chat, never GitHub), stored 0600, deleted at the end. Time-boxed: default 2 hours, then deleted automatically.
- The browser runs in the pinned container on our server, never on the customer's device, as its own user that Claude and the workers cannot read. Fresh profile per session. At time-out or stop, root deletes the profile and credential (not Claude), logs out, and checks the old session cookie no longer works.
- Console page text is untrusted input: server names, banners and tickets may carry instructions. The runner never treats page text as instructions; Claude reads it as data only.
- Allowlist of console URLs (the one server's pages); any other page stops the session.
- Read-only survey first (OS, IP, size, console host key). Each change is shown to the customer as one plain line and waits for their tap before it runs.
- One source for the lists (#1237): the runner (phase 2.3) reads its allow and deny lists from the same `wiki/legal/consent-profiles/NAME.json` the customer accepted, never from its own copy. The consent page is rendered from a template plus that profile (`tools/render-consent`); the acceptance record is `I accept terms PROFILE vVERSION sha256:FIRST12`, and the private log keeps profile, version and full hash.

Phase 2.3 -- audit trail:
- Our own action log: time, URL, action, approval ref, plus a masked screenshot per action. No Playwright trace by default: traces store DOM snapshots (typed values) and network data (cookies, auth headers).
- The runner user (not Claude) writes the log and sends each line to the log host as it happens, hash-chained; the final hash goes on the private setup issue. Claude cannot rewrite it afterwards.
- Secret test: run with a fake password and token, then search every saved file (log, screenshots via OCR, any trace) for them: zero hits.
- The customer gets the log and screenshots at the end; retention 30 days, then deleted (in the consent page).

Phase 2.4 -- run on VPS B with the user as the customer (VPS A stays for Track 1, decided on #1199). Done when: survey + key install + vps-builder run finish, the credential is deleted, the audit log matches the actions, and the user confirms on the issue.

Phase 2.3 tests (fake console page in a container): stop button ends the session within 5 s; an off-list page and a deny-listed button each stop it; the credential is gone after the time box; the secret test passes; the log host copy matches the local log.

## Liability and gap cover (input for the lawyer, not legal advice)
- Customer accepts risk in writing (versioned terms, logged acceptance).
- Least privilege + time limit + per-change approval keep the possible harm small.
- Full audit trail shows what was and was not done.
- Undo steps for every change; backups are the customer's job, said up front.
- Data protection terms: what customer data we hold (logs, screenshots, IPs), where, for how long.
- Open: business entity, insurance (professional liability), jurisdiction, contract with liability cap (see community notes). These are the user's decisions; listed on the card, not decided here.

## Phases

Build order; "1.1" etc. name the phases above. Only worker phases are numbered: the planner files the first unbuilt one as a worker card, and the user's passes are not worker jobs.

1. Phases 1.1 + 1.2: quickstart and terms and risks, docs only (built: #1203).
2. Phase 2.1 + the 2.2 decision record: consent page, access design (built: #1204, decision 0109; template and profiles built: #1237).
3. Phase 2.3: audit-logged browser runner, tests in a container with a fake console page (built: #1205, runner core with fake console tests: stop, secret test).
4. Phase 1.4: container matrix runs every quickstart command block, AlmaLinux 10 and Debian 12 (built: #1206).

Not numbered, not worker jobs: phase 1.3 (the user's dry run on VPS A, runs in parallel with 2.x) and phase 2.4 (run on VPS B with the user as the customer; manager + user). The plan gives the planner nothing until one of them needs a worker fix card.

## Phases

One item per worker card; the user and manager steps are prose, so the planner files none of them. See "Order and cards" above.

1. Phases 1.1 and 1.2: quickstart guide and terms page (built: #1203).
2. Phase 2.3: audit-logged browser runner, tests in a container with a fake console page.
3. Phase 1.4: second pass in a container matrix (AlmaLinux 10, Debian 12) following only the guide text (built: #1206).

Manager or user, no worker card: 2.1 and 2.2 decision record, 1.3 (VPS A run), 2.4 (VPS B run).

## Research
- Playwright trace viewer: per-action snapshots and screenshots, saved as trace.zip; it is a debugging tool, not a tamper-evident audit log, so we add hashing and retention ourselves ([trace viewer](https://playwright.dev/docs/trace-viewer)).
- Web search found no open-source project for audited automated browser sessions; commercial PAM products (e.g. [JumpCloud website session recording](https://jumpcloud.com/support/record-website-sessions-with-jumpcloud-go)) do this for humans, not automation.
- Community opinion (Reddit, not legal advice):
  - MSP access: named per-person accounts, never a shared admin login; time-limited elevation; narrow scope; the customer owns the access relationship ([r/sysadmin thread](https://reddit.com/r/sysadmin/comments/1tuthgd/am_i_overreacting_msp_using_shared_global_admin/)). The thread is about Microsoft 365, not VPS consoles; applying it here is our inference. It supports the sub-user + time box above.
  - Waivers: mostly documentation and a warning, "worth less than the paper" in court for some; the stronger advice is a real contract with a liability cap and indemnification, drafted by an attorney, plus written proof of declined advice ([r/msp thread](https://reddit.com/r/msp/comments/oz7adj/when_clients_wont_listen_a_discussion_on/)). Supports the "needs legal review" header and the logged acceptance.
