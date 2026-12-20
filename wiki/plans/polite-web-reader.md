# Plan: polite web reader (card #43 part 2)
<!-- Index: Polite web reader || robots.txt, delays, cache, stop on block (#43) -->

Status: done 2026-12-07 (modules/claude/research/web).
Why: heavy reading must run on the server (user is on a phone), and
it must never hammer or evade a site.

## Existing projects (rule 7; web search 2026-12-07)
- reppy (robots.txt parser with crawl-delay + cache):
  https://github.com/seomoz/reppy
- trafilatura (text extraction, domain-aware throttling CLI):
  https://trafilatura-epsilla.readthedocs.io/en/latest/downloads.html
- pyfetcher PolitenessEnforcer (per-host delays):
  https://pyfetcher.readthedocs.io/en/latest/_modules/pyfetcher/crawler/politeness.html
- R "polite" (design reference: bow, scrape, cache):
  https://cloud.r-project.org/web/packages/polite/readme/README.html
Reddit: not checked (unattended run).
Choice: Python standard library only (urllib.robotparser has
crawl_delay/request_rate; html.parser for text). No new dependency
(rule 6); trafilatura stays an option if text quality is poor.

## Design: `modules/claude/research/web`
- `web get URL`: http(s) only. Reads the host's robots.txt (cached
  24 h); disallowed -> refuse (exit 4). Waits max(crawl-delay, 5 s)
  since the last request to that host. Prints readable text (no
  script/style). Result cached 24 h (same URL = no request).
- 403, 429 or 503: writes a BLOCKED file for that host and refuses
  that host from then on (exit 3), until a person deletes it.
- Limits: 30 s timeout, 2 MB max, generic User-Agent without any
  personal data.
- `web status`: blocked hosts, request count.
- Every live request logged.

## Tests
Local test server (robots.txt with Disallow + Crawl-delay, a page, a
429 page): text output, cache hit, disallow, delay honoured, block ->
stop, non-http refused. Break-it each guard.

## Progress
- Built: modules/claude/research/web. Tests 10/10 (local servers);
  break-its for robots, block, honouring a block, delay, cache all
  caught. Live: code.claude.com/docs/en/setup read with 2 requests.
