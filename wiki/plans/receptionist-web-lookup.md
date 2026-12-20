# Plan: receptionist web lookup, quarantined (#117, #220)
<!-- Index: Receptionist web lookup, quarantined (#117, #220) || approved, building -->

Status: building: step 5 left; steps 1, 2 (#1124), 3 (#1262, real fetcher wired, still behind WEB_TURN=1) and 4 built. Built: fetch-url-safely (#117 step 1, 2026-12-12) and tap-to-summarize via /api/lookup (#220, decision 0049, 2026-12-13: cap, lock, log). Not built: real fetcher not wired (the chat web turn is behind WEB_TURN=1, off by default), the receptionist prompt and limits-page text.

User choice (#117, 2026-12-12): option a, "quarantined web
access". Same pattern as Reddit research (decision 0033).
Reviewed by a fresh subagent (2026-12-12); its MUST items are
folded in below.

## Threat
- A web page can hide instructions for an AI. The receptionist
  can route work to Claude (ROUTE tags) and write notes
  (recent.md), so a page could try to file tasks or plant text
  that later turns act on.
- Untrusted text the receptionist already reads (recent.md holds
  GitHub comments) could plant a fetch of an attacker URL that
  carries data out in its query string.
- The app runs on the private WireGuard address; a fetched URL
  could aim at internal services (SSRF).

Sources: dual LLM pattern
https://simonwillison.net/2023/Apr/25/dual-llm-pattern/ ;
design patterns https://arxiv.org/pdf/2506.08837 ; summarizer
hijack https://www.forcepoint.com/blog/x-labs/html-payload-hijacks-email-summarizer
Community (Reddit, quarantined summary): injection steered a
local tool-using agent 4/10 times; consensus "may always fall
for it" -> keep the privileged side's powers small.
Existing projects: fetch-guard, mcp-airlock (MCP servers, new
third-party deps). Not adopted: stdlib checks below are small
and fully tested with mutants; agent-firewall already exists.

## Scope v1 (decided: narrower than asked, safer)
Only URLs the USER supplied: typed in their own message, or
long-pressed (#220). The receptionist cannot start a fetch.
No web search in v1. Later (own step, needs confirm tap):
receptionist-proposed search/URL, shown to the user first.

## Design
1. Fetcher (code, no LLM), modules/agent-firewall/fetch-url-safely:
   - Opener built from HTTP+HTTPS handlers only (no file:,
     ftp:), ProxyHandler({}), ports 80/443, no userinfo.
   - getaddrinfo once; EVERY A/AAAA must be global; normalize
     ipv4_mapped; block NAT64 64:ff9b::/96, 6to4 2002::/16,
     0.0.0.0 and the host's own interface addresses (incl.
     public). Connect to the checked IP (Host header + SNI for
     the name): no second resolve (DNS rebinding).
   - Redirects: own handler, full check each hop, max 3.
   - Content-Type text/html or text/plain checked before body;
     Accept-Encoding: identity; 1 MB cap while reading; 20 s
     total deadline, not per socket op.
2. Summarizer: tool-less Haiku (`--tools ""`, `--restricted`,
   empty cwd, low max-turns), as summarize-reddit-quarantined.
   agent_firewall scans raw + summary; summary wrapped.
3. comms-app web turn (only when the user message holds a URL,
   or /api/lookup from long-press):
   - Answer turn runs with `--tools ""`, NO --resume and no
     session persistence; the normal sid stays for later turns.
   - On that turn: ROUTE ignored, LOOKUP ignored,
     record_recent and route_chat skipped.
   - Answer labelled "(from the web, unverified)"; log row
     marked web:true; hand-over to secretary labels it
     web-derived.
   - Answer rendered as text only (check add() uses
     textContent; test with an <img> payload).
   - Daily cap LOOKUP_DAILY_MAX=20, counted before the fetch,
     in a file under a lock, Chicago day.
   - Status line "looking it up..."; total deadline 240 s.
4. Log receptionist-lookups.jsonl (mode 600): requested URL,
   final URL, resolved IP, bytes, flags, tokens.

## Steps (each: tests + mutants, ship)
1. Fetcher + SSRF tests: 127.0.0.1, decimal/octal/hex,
   ::ffff:127.0.0.1, 10.x, own IPs, rebinding stub (public
   then loopback), redirect to private, proxy env set, file:,
   size cap, wrong type. One mutant per guard.
2. Web-turn isolation in comms-app, with a stub fetcher:
   no resume, no tools, ROUTE/LOOKUP/record_recent/route_chat
   skipped (test: later normal turn unaffected), label, cap.
3. Wire real fetcher + summarizer; SUSPECT flag reaches the
   answer.
4. Long-press a link (#220) -> /api/lookup.
5. Receptionist prompt + limits page; restart app; live test;
   user verifies.

## Out of scope
- Search, receptionist-started fetches (later, confirm tap).
- Logged-in pages, cookies, JavaScript pages.
- 2FA for boundary changes: own card #249.

## Rollback
Remove the web-turn branch; no server config changes.

## Phases (each one worker card, in build order; "built: #N" marks a built step)

1. Fetcher with the SSRF guards, `modules/agent-firewall/fetch-url-safely`, and its tests (built: #117).
2. (built: #1124) Web-turn isolation in comms-app with a stub fetcher: no resume, no tools, ROUTE, LOOKUP, `record_recent` and `route_chat` skipped, label "(from the web, unverified)", daily cap. Tests and mutants as in step 2 above.
3. (built: #1262) Wire the real fetcher and the tool-less summarizer into the chat web turn; the SUSPECT flag reaches the answer.
4. Long-press a link, `/api/lookup`, decision 0049 (built: #220).
5. (built: #1276) Receptionist prompt text and limits page text for the web turn (the code and tests only).

Not in the list (need a deploy tap or the user): restarting the app, the live test and the user's check.
