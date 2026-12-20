# Plan: I check GitHub pages for the user (#121)
<!-- Index: Checking GitHub pages for the user (#121) || proposed -->

Status: decided 2026-12-10, no build steps (not a step plan): option 1 (API first, plus pictures #120); option 3 only if the user asks. Card #121.

## Why
#68: the user could not find "Review deployments" on a page I
linked and asked: "could you open the browser for me and check
what it shows".

## Options
1. API first (no new software, no new login). Most pages are
   API data: run status, pending deployments, who can approve.
   I already use `gh api`; I can quote what the page is built
   from. Gap: it cannot show how the PAGE looks on a phone.
2. Headless browser, logged OUT. Shows public pages as a
   stranger sees them. Most of our pages are private (404).
3. Headless browser, logged IN as the user. Sees exactly what
   the user sees, but needs the user's GitHub session cookie on
   the server: a new secret with full account power (more than
   the scoped gh token). Security boundary: needs the user's yes.

## Proposal
- Now: option 1, plus pictures (#120) so the user can show me
  the screen.
- Option 3 only if the user wants it after reading the risk.

## Not in scope
- Clicking buttons for the user (approvals stay the user's).

## Community opinion (Reddit, not official docs)
Searched 2026-12-10 via summarize-reddit-quarantined
(r/selfhosted: nothing on topic; r/ClaudeAI: "playwright logged
in browser session cookies security").
- Main worry: giving an AI agent the session cookies. One
  open-source project (Kelpie) exists only to keep cookies out
  of the model's reach.
- Logged-in sessions on a rented server are only as safe as
  the server.
Fits the proposal: no logged-in browser unless the user asks.
