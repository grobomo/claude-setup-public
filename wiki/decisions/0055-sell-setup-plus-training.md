# 0055: sell setup plus training on the customer's server; no hosting
<!-- Index: 0055 Sell setup plus training; no hosting (#235) || proposed -->

Status: proposed 2026-12-13 (claude2, card #235). Records the user's answers in [plans/sell-as-product.md](../plans/sell-as-product.md) (Phase 0). The manager or the user accepts it.

## Context
The user asked (#235) whether others could use this system, maybe as a hosted service that deploys and manages their Claude VPS servers (security audits, patching, user management), and what the challenges are. The research report and the plan answered the "what"; the plan's Phase 0 asks for one decision: how we sell it. The user answered twice on 2026-12-12 (quoted in the plan). One fact was still open: which Anthropic terms a business customer runs under. Checked 2026-12-13, quotes below.

What Anthropic says (official pages, read 2026-12-13; not legal advice):
- Two sets of terms: "Commercial Terms of Service - for Team, Enterprise, and Claude API users" and "Consumer Terms of Service - for Free, Pro, Max, and Ultra users". Pro/Max/Ultra limits "assume ordinary, individual usage". Source: https://code.claude.com/docs/en/legal-and-compliance
- Subscription (OAuth) login "is intended exclusively for purchasers of" those plans, and "Anthropic does not permit third-party developers to offer Claude.ai login into their own applications". An end user may "sign in to the unmodified Claude Code binary with their own Claude subscription". Customers "may not pay for, resell, or intermediate Claude usage on their end users' behalf". Same URL.
- Commercial Terms A.1 allow use "to power products and services Customer makes available to its own customers and end users"; D.4 bars efforts to "resell the Services except as expressly approved by Anthropic". Source: https://www.anthropic.com/legal/commercial-terms
- Consumer Terms: "You may not share your Account login information, Anthropic API key, or Account credentials with anyone else." Source: https://www.anthropic.com/legal/consumer-terms

## Options
A. Open source + paid setup and training. We install it on the customer's own server under the customer's own Anthropic account, train their IT staff, then hand over. No access kept.
B. Open core: free base, paid extras (fleet view, phone app relay).
C. Hosted: we run the servers and Claude for the customer (the card's first idea).

## Choice
A. C only as a demo sandbox: fake data, no Claude, no real server, never real customers. B stays a later option (plan Phase 4, behind its gate).

## Why
- The user's own answers: "no hosting (too much work and liability)"; "A and C just to see if possible, maybe just for demos at first".
- Terms: under C we would hold or pay for Claude usage on the customer's behalf, which the docs forbid ("resell, or intermediate") unless Anthropic approves. Under A the customer signs in to the unmodified Claude Code with their own account, the case the docs allow.
- Liability: C means we hold root and data on customer servers around the clock. A hands over and keeps nothing.
- Cost to learn: A needs no billing, accounts or tenant isolation, so the demand test (plan Phase 2) costs almost nothing.

## Consequences
- Every customer needs their own Anthropic account. A business should use Team, Enterprise or the API (Commercial Terms); Pro/Max are written for individual use. The setup guide must say so and must never ask the customer for their login or API key: they sign in themselves during the handoff.
- Our setup scripts must use the unmodified Claude Code binary (true today: we install Anthropic's release).
- Any later hosted or reseller plan needs written approval from Anthropic sales first (Commercial Terms D.4). That is a new decision record, superseding this one.
- Not checked: tax, contracts and insurance for paid setup work (plan Phase 3), and a trademark search for a product name (plan Phase 0). Both before the first paid customer.
