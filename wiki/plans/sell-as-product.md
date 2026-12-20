# Plan: sell the setup as a product (#235)
<!-- Index: Sell as a product (#235) || phase 0 decided (0055), phase 1 next -->

Status: building: phase 0 done (decision 0055); phase 1 steps 1-5 not built (trademark search, one install command and README per module, Team/Enterprise/API line, fresh-VPS timed install, final PII scan). Phases 2-4 are gated. Audited 2026-12-16.

Ask (user, #235): "Would like to market this todo app as a product to sell". After the research report: "plan deeper".

Facts this rests on (from the #235 report, sources there):
- Subscription logins are for the plan buyer only; third parties may not offer claude.ai login (code.claude.com/docs/en/legal-and-compliance). So every customer brings their own Claude account or API key.
- Nobody found bundles hardening + patching + gsu runs with audit + issue-board workflow + phone app. That bundle is the offer.

## What we sell (one sentence)
"Your own Claude Code worker on your own server, managed from your phone, with every root action planned, approved and audited."

## Roadmap, each phase with a go/no-go gate

Phase 0 -- decide (no code, 1 week)
- Pick the model: A) open source + paid support, B) open core (free base, paid app/fleet), C) hosted "we run it". Recommend A first: lowest liability, no multi-tenant work, tests demand.
- Name check (trademark search) and a decision record.
- Gate: user picks A/B/C. Done: decision record [0055](../decisions/0055-sell-setup-plus-training.md) (A; C as demo only). Trademark search still open.
- The user's answer (#235, 2026-12-12): no hosting (too much work and liability). Install it on the customer's own VPS with the customer's own Anthropic subscription, then train their IT staff to run it with their own Claude. Claude builds the automation to deploy and train new clients. This is A, sold as setup plus training.
- Second answer (#235, 2026-12-12): "A and C just to see if possible, maybe just for demos at first". So: A first; C only as a demo sandbox (fake data, no Claude or real server access), never hosting real customers.

Phase 1 -- publishable (2-4 weeks, mostly already planned under rule 8)
- Finish the PII scan, README per module, one install command, docs site (wiki pages are already public).
- Rename leftovers (gsu run #227), unify UI (#217) so screenshots look like one product.
- Install test on 3 fresh VPSes (AlmaLinux, Debian, Ubuntu) from the README only, timed.
- Gate: a stranger-style install works in under 30 min with no help.

Phase 2 -- demand test (4 weeks, near zero cost)
- Public repo + a 2 min demo video (issue -> Claude builds -> approve gsu run), recorded from an emulated phone screen: a headless browser at a phone viewport, showing demo data only (user, #235: "Can you emulate a phone screen instead?").
- Post where builders are: r/selfhosted, r/ClaudeAI. Hacker News "Show HN" is optional and weak evidence (#187: the user trusts Reddit and Stack Exchange more). Server Fault only for real technical questions.
- Measure: stars, install count (opt-in ping, off by default), issues from strangers, "would you pay" form.
- Gate: e.g. 50+ installs or 10+ "would pay" answers. Below that: keep it as a hobby, stop here.

Phase 3 -- first money (only if phase 2 passes)
- Paid setup/support: we install and tune it on the customer's server, their account, fixed price. No root kept after handoff.
- Needs: simple contract (scope, no liability for their data), invoicing, a support issue repo.
- Training: a short course for the customer's IT staff (how to read the board, approve a gsu run, update, recover), written as wiki how-tos their own Claude can also read.
- Deploy automation: one onboarding script plus a checklist issue that Claude works through on a new client server (install, tests, first gsu run, handoff report). Rehearsed on a fresh VPS before the first client.
- Anthropic plan per customer: checked 2026-12-13, see [0055](../decisions/0055-sell-setup-plus-training.md). A business uses Team, Enterprise or the API (Commercial Terms); the customer signs in themselves; we never hold their login or key.
- Gate: 3 paying customers and support time per customer known.

Phase 4 -- product (only if phase 3 passes)
- Paid app tier: fleet view, multi-user, hosted phone app relay.
- Needs: accounts, billing (Stripe), tenant isolation, security review, insurance, maybe a company. No company work before this phase: the goal is side income for now (#235).

## Risks and how each phase limits them
- Anthropic ships the same thing: phases 1-2 cost little, so we learn early.
- Liability for root on customer servers: phases 1-3 never keep access.
- Support load: phase 1 gate (install with no help) before any promise.
- Licensing: never resell Claude access; customer's own account always.

## Open questions for the user
1. Model: answered (A, setup plus training on the customer's server).
2. Time: answered (side income for now, maybe full time later).
3. Demo video: answered (emulated phone screen, demo data).

## Phases
Phase 0 decision record: done (0055, card #235). Roadmap phases 2-4 are gated (see Status) and not listed here. Roadmap phase 1 as one card each, in this order (each fits one PR):
1. Trademark search for a product name; record it.
2. One install command plus a README per module (first-time steps).
3. Setup guide line: "business customers: Team, Enterprise or API; you sign in yourself" (from 0055).
4. Fresh-VPS install test on AlmaLinux, Debian, Ubuntu from the README only, timed (phase 1 gate).
5. Final PII scan of the public repo (rule 8).
