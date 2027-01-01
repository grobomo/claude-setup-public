# Plan: sysadmin agent browsing of the VPS provider panel under a plan (#4733, part of #1728)
<!-- Index: Sysadmin agent browsing of the provider panel (#4733) || plan only: browsing plan format, guard approval and kill, gsu login, read-only first -->

Status: planned. Plan only; nothing here is built. Extends [security-guard](security-guard.md) and [online-browsing](online-browsing.md). Reuses the console runner ([console-session-sign-in](console-session-sign-in.md), [console-box-image](console-box-image.md), decision 0109) instead of a new browser stack.

## Goal
A sysadmin agent reads the customer-or-own VPS provider panel (inventory, plan, status) in a browser, while a rule-based guard approves what it may do, sees every page load and click, and ends the session on the first step outside the approved plan. The agent never holds the panel password.

## How I read the card
- "Plan first, no build": this page, one review, then one card per phase.
- Most parts already exist in pieces, so the new work is the glue:
  - page lock, deny labels, action log, sign-in, MFA wait, time box: `modules/console-runner` (provider profile, `console_runner.py`, `sign_in.py`, `credential_intake.py`).
  - drift and activity checks, hash-chained log: `modules/monitoring/security-guard`.
  - root-side approval and audit: gsu (decision 0027) and its audit report.
  - the missing pieces: a **browsing plan** file, a **guard rule that approves it**, a **live watch that can kill**, and an **audit that compares log with plan**.

## 1. Browsing plan format
One small JSON file per session, written by the agent (or manager), never trusted until the guard approves it. Same spirit as a gsu plan: what is read before the yes is exactly what runs.

- `plan_id`, `card`: unique id and the board card that asked
- `provider`: name of an installed provider profile (the profile owns the base address, never the plan)
- `mode`: `read` (phase 1) or `write` (later, needs its own plan, see 4)
- `allow_pages`: list of page patterns, each ending in `$`, each with `{server_id}` or another fixed id, so no other server or account page matches. Subset of the profile's `allow_pages`
- `allow_actions`: fixed verbs only: `open`, `read_text`, `screenshot`, `click` with a named label from the profile's allow list. No free text entry except the sign-in form (handled by the runner, not the agent)
- `forbid_actions`: always on, cannot be removed by a plan: reinstall, power off or reboot, delete or destroy, rebuild, rescue, billing or payment, password change, 2FA change or reset, add or remove SSH key, API token create, account email or contact change, sign-up, SSO link
- `time_limit_s`: hard cap (default 900, max 3600), counted from sign-in
- `max_pages`: cap on page loads (default 30)
- `stop_on`: fixed: any request outside `net_allow`, any deny label seen under the pointer, any download, any new tab or popup

The forbid list is a floor that the guard adds itself. A plan that lists a forbidden action is refused, not trimmed, so a mistake shows.

Privacy: a plan holds patterns and ids only. The real base address, server ids and IPs live in the private profile (howto `console-provider-profile.md`); results (plan name, status, region) go to the private wiki, and IPs never go to the public wiki, the card or the log sink.

## 2. Guard: approve by rule, watch, kill, audit
New rules live beside the existing activity rules in `modules/monitoring/security-guard/`, each with hit and miss tests (design point of security-guard phase 5).

**Approve by rule (no human for read mode):**
1. Schema check: unknown key, missing key, wrong type: refuse.
2. `mode` is `read`; `allow_pages` are a subset of the profile's; every `allow_actions` verb is on the read list; no forbidden word in any label; `time_limit_s` and `max_pages` within caps.
3. The plan file is hashed; the hash is written to the guard's chained log as `plan-approved` (plan id, hash). A change after approval changes the hash, and the runner refuses to start on a mismatch.
4. The approver is the guard's rule, not the agent that wrote the plan. The agent cannot approve its own plan, and the approval file is in a directory the agent cannot write (decision 0010: one GitHub account for everybody, so an approval comment on a card is not proof; proof is a root- or guard-owned file).
5. A write-mode plan is never approved by rule (see 4).

**Watch every page load and click:** the runner already routes each navigation and click through `console_runner.py` (URL lock, deny labels, network allow list, chained action log). The guard's new part is an independent second check: a watcher process, running as a different user from the runner, reads the runner's action log as it grows and compares each line with the approved plan. The runner is not the only enforcer, so a bug in the runner's own lock does not decide alone. Lines the watcher counts: page load, click, request blocked, download, popup.

**Kill:** on the first line outside the plan (page not in `allow_pages`, verb not in `allow_actions`, forbidden label, page cap, time cap, log gap or broken hash chain) the watcher ends the session: stops the box, deletes the session file, writes `plan-violation` to the guard log, and raises a finding. It flags and kills; it never retries. A watcher that stops is itself a finding (the guard's 1 h heartbeat already exists; here the runner refuses to start without a fresh watcher heartbeat, so it fails closed).

**Audit afterwards, like the gsu audit:** at session end, a root- or guard-side script writes one report: the approved plan (as granted), the actions taken, per plan line "used / unused", and any extra action. An extra action is a finding even when nothing was blocked. The report is posted as a private record (same route as `post-sudo-audits-to-github.sh`: no secrets, no IPs in the public text), and a session with no report is a finding.

## 3. Login: the user enters the credential once; the agent sees only a session
- Reuse option A of `console-session-sign-in.md`: `credential_intake.py` reads the password with no echo into a 0600 file on a tmpfs, and the runner types it into the profile's sign-in form. The step runs as a gsu step (`gsu-ask`, see `gsu-ask.md`) that the user types; in the approval queue it waits silently in **Pending approval** (decision 0063) until the user's gsu run.
- What is new for a standing sysadmin use: a **root-only secret store** instead of a 2 h drop. A file under `/var/lib/...` owned by root, mode 0600, read only by the runner's service user through a root wrapper; the user writes it once in a gsu step. The agent's own account cannot read it (0700 parent, checked by a test that runs as the agent user).
- **The agent gets a session, not the password.** The runner signs in inside the box and keeps only the browser session (cookies) in the box's private profile dir, never in any path the agent reads. The agent calls the runner with plan actions and gets back text and masked screenshots. Session cookies are as sensitive as a password for the session's life, so: session bound to the box, deleted at the time limit and on any kill, never written to the log or returned.
- **2FA:** the customer approves the push or code on their own device; no TOTP seed is stored (decision 0109). The runner waits on the MFA page with a timeout. A panel that forces re-login for every session means the user taps approve each time; that cost is accepted, and is the reason read sessions are batched (one plan, one sign-in).
- **Not done here:** storing a password on disk long term is a bigger step than the 2 h drop. It is its own decision record (phase 2 below); the fallback stays the 2 h drop per session.
- Secret test (0257): a fake password in every test; search log, screenshots (OCR), files, argv and env for the value; zero hits.

## 4. Read-only first; write later under its own plan
- **Phase-1 scope (read):** inventory page, plan name, status, region, a list of servers, the IPs (kept private: shown only to the private record, masked in the public wiki, card text and log sink). No clicks except navigation links named in the profile.
- **Write** (reboot, rescue mode, snapshot, firewall rule, reverse DNS) is a different risk class. It needs: its own plan document, a named action with the exact target and the exact label, a per-action yes from the user on the phone (decision 0045: the user presses the button; a yes comment cannot be trusted because it can be forged from the same account), and a fresh audit. Reinstall, delete, billing, password and 2FA changes stay forbidden in every mode; they are done by the user in the panel.
- No write phase is filed by this plan. It waits for the user's decision after phase 4 is proven.

## Research
- Reddit (rule 7), answered 2026-12-31 for all three queries (r/sysadmin, r/selfhosted, r/linuxadmin). Result: **no thread covers this topic directly**; the search text was off-target. It is community opinion from a few comments, not evidence, and no phase depends on it. What it does say, and where the plan already answers:
  - Do not give an agent root, admin or control-panel credentials; scope it to least privilege (r/sysadmin, about 2-3 comments agree) -> section 3 (the agent gets a session, never the password) and section 4 (read-only first).
  - "Up to date" in a dashboard can hide a broken host; verify state on the host, not from a panel (r/sysadmin, 2 comments) -> phase 11 treats panel text as a status claim only; the audit report is the proof of what the agent did, not of the server state.
  - Approval belongs in a change request / ITSM, not in the access tool; existing tools (Satellite, Foreman+Katello, Uyuni, Teleport) already do RBAC and logging (r/linuxadmin, 1-2 comments) -> those manage SSH and patching, not a browser panel; the plan keeps approval as a guard-owned file and the user's phone press (decision 0045). No change.
  - A guard that is down stops everything, and issued access cannot be revoked (r/linuxadmin, the tool author's own admission) -> the plan fails closed on purpose (phase 5), and the session cookie lives only in a box profile dir deleted at the end (phase 8); short life is the revoke.
  - Audit-log purge was left unmanaged in that tool -> phase 7 keeps reports in the private record; log retention is named there as a check for the card.
  - Bug seen there: a plan made with no version stored null and used the latest at run time -> phase 1 refuses a plan with an empty or null field (added to its tests).
  - r/selfhosted: nothing relevant (skepticism of AI-written projects, DNS and paperless threads).
- Already on file, used as input: [research: admin and agent-monitoring tips vs the guard](../research/linux-admin-agent-monitoring-tips.md) (#4704: tip T8 log blocked attempts too; T11 egress allow list; S7/S8 sandbox and proxy limits). Gap cards there (exe check, execve audit rule) stay separate.
- Topic + GitHub (rule 7, second step), web search 2026-12-31 (#4737). Findings, all unvetted (no rule 6 review, not used):
  - Playwright MCP has `--allowed-origins` and `--blocked-origins` (blocklist first, default allow all), but its README says origin filtering is not a security boundary and does not cover redirects (https://playwright.dev/mcp/configuration/options, https://raw.githubusercontent.com/microsoft/playwright-mcp/v0.0.68/README.md). So the guard's own net_allow and watcher stay required.
  - Chrome DevTools MCP had no origin allow list at issue 239 of ChromeDevTools/chrome-devtools-mcp (a feature request citing Playwright MCP).
  - vercel-labs/agent-browser: declarative action policy (allow, deny or confirm per action, default deny possible); its docs say the domain allow list fails in some attach or profile modes and advise network egress controls too (https://agent-browser.dev/security). Closest match to allow_actions; candidate for a phase 0 rule 6 review.
  - CELLMATE, a research browser-agent sandbox with per-task policies (https://arxiv.org/abs/2512.12594). An LLM picks the policy, which this plan rejects (the rule approves, not a model); useful as a design reference only.
  - Recurring idea across all four: default deny plus a network-level egress limit, because in-browser filters leak. This matches the plan's net_allow and fail-closed watcher.
- Rule 6 (dependencies): **no new tool is needed.** The plan uses what is already pinned in [dependencies](../inventory/dependencies.md): the Playwright wheel and the chromium-headless RPM (decision 0332 for the box). So `wiki/inventory/dependencies.md` is unchanged.
- Vendor side: check each provider's terms for automated panel access before the first real session ([provider-terms-review](../howto/provider-terms-review.md)); a provider API token with a read-only scope is a better route than a browser where it exists (option C of `console-session-sign-in.md`). The plan's default is the browser only for panels with no such token.

## Risks and what answers them
- Prompt injection on a panel page ("click Reinstall"): forbid list is a floor; allow_actions are named labels; the watcher kills on the first deviation; the runner cannot type free text
- The agent approves its own plan: approval is a guard-owned file; agent cannot write that directory (test as the agent user)
- Runner bug lets a click through: second check by the watcher from the log; mutation test: switch off the runner's lock, the watcher still kills
- Watcher dead or log cut: fail closed: no fresh heartbeat, no start; a hash chain gap kills
- Session cookie theft: box-only profile dir, deleted on end and kill, never logged
- Forged approval comment: no approval by comment anywhere (0010, 0045)
- IP leak in a public page: results go to the private wiki; leak scan; test greps the output
- Provider bans automation: terms review first; read-only, low rate, time limit

## Phases
Each item is one worker card unless it says "user".
0. Research close-out and profile: the Reddit answers are folded in (see Research); do the rule 6 review of any GitHub candidate (Research), choose the first provider, write its private profile with `check-console-provider`. No code. The user names the provider (not a secret).
1. Plan format: `check-browsing-plan` (schema, forbid floor, caps) and an example plan. Labels are allowed by exact profile label plus page pattern, never matched by forbidden-word substring alone (localized, icon-only and Unicode-variant labels); the forbid words are a second net. Tests: a null or empty field in a plan refused (never filled in at run time); each forbidden word and case or Unicode variant refused; extra allowed page refused; over the caps refused; a plan cannot name a `provider` other than the one the card was filed for. Mutation: drop the forbid floor.
2. Runner events: `console_runner.py` logs popup, new tab, download and blocked request lines, and the inventory page works with a list of servers (the plan's `{server_id}` patterns vs the runner's single-target lock: the first provider's profile decides; a list page is read-only and allowed by its own pattern). Prerequisite of the watcher. Tests: each event gives one log line on the fake console.
3. Plan check and approval record, as a launcher: a guard-owned launcher (not the runner) checks the approved plan hash and then starts the runner; the agent calls only the launcher. The plan file is copied into a guard-owned directory at approval, so a swap after approval changes nothing (test: swap the original after approval; the run uses the copy or refuses). Tests: agent user cannot write the approval directory; changed plan refused; write mode never approved. Mutation: skip the hash compare.
4. Watcher: a second process, as another user, tails the sink copy of the action log (`log_sender`, not the file the runner can rewrite) and compares each line with the plan. Kills on the first off-plan line or a hash-chain gap. Tests per off-plan case on the fake console; mutation: switch off the runner's lock (watcher still kills), ignore a chain gap (test fails).
5. Fail closed: the runner flushes each action and proceeds only on the watcher's ack, and stops itself on a stale heartbeat mid-session, not only at start; a failed kill (stop errors) is retried and raises a finding. Tests: kill the watcher mid-session, the run stops; stop command fails, finding. Mutation: check the heartbeat only at start.
6. Returned text is data: page text and screenshots returned to the agent are capped, IPs and account ids masked before they reach the agent (the private record gets them through a separate route that the agent cannot call), and marked as untrusted data. Tests: planted IP and an injected "click Reinstall" line in a fake page.
7. Audit report: plan as granted, actions, used and unused, extra action = finding; a session with no report in N minutes is a finding (owner: the guard timer). Private record only. Tests: extra action shows; missing report after a crash is detected. Mutation: drop the extra-action check.
8. Session cleanup: cookies live only in the box profile dir; deleted at the end, at a kill, and at box start (after a crash or power loss); `export_session.py` cannot export them. Tests: crash then start leaves no profile; grep log, screenshots and exports for the fake cookie.
9. Decision record, its own card: the login store. The chosen option in [console-session-sign-in](console-session-sign-in.md) is the 2 h tmpfs drop deleted at the time box (0109). A standing root-only store reverses that, so it needs its own decision with the user: keep the 2 h drop per session (default, so the user types it each time) or accept a standing store. Nothing below assumes the standing store.
10. Login step (user): the gsu step that writes the credential (waits silently in Pending approval). Needs a sudo plan and the user's yes. Secret test with the fake password; test that the agent user cannot read the file.
11. First real read session (user): inventory on the chosen provider in a gsu window; the audit report is the proof.
12. Write actions: separate plan and decision, only if the user asks.

Order: 0, 1, 2, 3, 4, 5, 6, 7, 8 (worker cards), 9, then 10, 11. The guard's approval state lives under a guard-owned directory: creating that directory and user is a gsu step, so card 3 ships the code and its tests in a temp dir, and the install joins step 10's sudo plan. Security-guard phase 4 (2FA, #249) is built but not installed; this plan does not depend on it: read mode is approved by rule, and write mode is not approved by any rule.

## Review (fresh subagent, 2026-12-31)
Two fresh subagents read the first draft. Their points, and what changed:
- The watcher could not see popups, downloads or requests (the runner logs actions only): new phase 2.
- The runner checking its own approval is circular; the agent could call the runner directly: the launcher in phase 3, a copy of the plan in a guard-owned directory (swap after approval).
- The hash chain alone does not stop a hostile runner from rewriting its log: the watcher reads the sink copy (phase 4).
- Only start-time heartbeat check, and a failed kill was undefined: phase 5.
- Page text is an injection path and IPs reach the agent: phase 6.
- The standing secret store contradicted the chosen option and 0109: the decision is now its own card (9) and is not assumed.
- Session cookies after a crash: phase 8.
- Phases were too big; mutations were missing: split into 0-12, with a mutation on each.
- The "phases 1-4 touch no root" claim was wrong for the approval directory: now stated in Order.
- Label matching by substring is weak: exact label allow in phase 1.
Not folded in: none dropped. Open for the user: which provider (phase 0) and the login store (phase 9).
