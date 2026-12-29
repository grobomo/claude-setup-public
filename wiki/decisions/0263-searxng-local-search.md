# 0263: SearXNG as a local research search engine
<!-- Index: 0263 SearXNG as a local research search engine || pinned rootless container, localhost only (#151) -->
Topics: deploy-and-services

Status: accepted (2026-12-28). Card #151, split from #107.

## Context
Claude needs a web search for research without accounts. #107 allowed SearXNG, including its browser User-Agent (narrow exception: SearXNG only). Plan for a home exit: wiki/plans/searxng-via-home.md.

## Options
1. SearXNG in a rootless podman container (chosen).
2. Direct DDG HTML scraping: from this datacenter address DDG answered nothing usable (0 results on 5 of 5 queries; SearXNG reports "access denied" and suspends the engine).
3. Marginalia / Arctic Shift only: both failed on 5 of 5 queries during the test (Marginalia read timeout, Arctic Shift HTTP 500), so no basis to rely on them.

## Choice
Option 1: image pinned by digest (2026.12.20-7338ddb46, picked because the 2026.12.26 latest was 2 days old and the cooldown is 7 days), `--read-only`, `--cap-drop=ALL`, no-new-privileges, published on 127.0.0.1 only, 3 engines, one query every 20 s in tests. Files: modules/searxng/.

## Test result (2026-12-28, one run, datacenter address)
- Brave engine: 20-26 results per query, usable titles. But every result URL came back as a relative redirect path (`/go/v1/...`, no host), so the links cannot be opened. Needs a fix (another engine, or the proxy/home exit) before Claude can rely on it.
- DuckDuckGo: access denied, same as the direct scrape.
- stackoverflow engine: no results appeared for these 5 queries.
- Side-by-side of the 5 queries: SearXNG 20-26 titled hits each; DDG 0; Marginalia timeout; Arctic Shift 500.

## Consequences
Not ready to use for research yet: the URL problem and the blocked engines remain. Next step (new card): try mojeek/startpage/wikipedia/marginalia in SearXNG (they did not load with `keep_only` here; cause not found), and test the home exit from the plan.
