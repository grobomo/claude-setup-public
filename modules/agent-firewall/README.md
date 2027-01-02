# agent-firewall

Screens text one agent passes to another (#83, plan
wiki/plans/agent-firewall.md, decision 0033). Stdlib Python only.
Flags, never blocks: callers decide.

After the rebuild (decision 0174): the hub ingest step wraps
all outside text once, before any role reads it; callers stop
wrapping by hand. What it scans does not change.

- `agent_firewall.py`: `scan(text)` -> list of rule names
  (instructions, hidden unicode, base64 blob, shell pipe, url, fake
  envelope); `wrap(text, source)` -> data envelope with a random
  closing token, so text inside cannot end it early.
- `scan-agent-handoff`: CLI. Reads stdin. `--source S`, `--wrap`,
  `--log FILE` (flagged only, mode 600), `--strict` (exit 3 on
  SUSPECT).
- `summarize-reddit-quarantined`: code fetches Reddit; a Haiku with
  no tools (and `--restricted`, so no user hooks) summarizes; both
  raw text and summary are scanned. Prints only the wrapped summary.
- `fetch-url-safely` URL: code (no LLM) fetches one page for the
  receptionist (#117, plan wiki/plans/receptionist-web-lookup.md).
  SSRF guards: http/https on 80/443, no user:pass@, one DNS
  lookup where every address must be global and not this host's
  own, connect to the checked address (no rebinding), no proxies,
  each redirect re-checked (max 3), text/markdown, text/html or text/plain only,
  1 MB cap, 20 s total. Page text on stdout, JSON meta on stderr.
- `summarize-url-quarantined` URL: fetch-url-safely, then the same
  Haiku quarantine as Reddit (#220). Prints "raw screen: ..." and
  the wrapped summary. Used by the todo app's link Summarize.
- `quarantine.py`: the shared Haiku + scan step both summarizers
  use (decision 0033).
- `hooks/`: `firewall-pretooluse.py`, the PreToolUse hook.
- `managed-settings-firewall.json`: the managed PreToolUse
  setting (matcher WebFetch, WebSearch, Bash, Read; runs the
  hook with python3 -I; blocks on hook failure).
- `install-managed-hooks.sh`: run as root only (a security
  boundary, needs the user's yes). Copies the hook and scripts
  to a root-owned dir and writes the settings as a managed
  drop-in. `--undo` removes, `--print-pins` shows sha256,
  `--dest DIR` (tests) writes under DIR without root.
- `tests/`: one `test_*.sh` per script and hook.

## First steps

Scan a made-up injection by hand, after the tests:

```
cd modules/agent-firewall
for t in tests/test_*.sh
do bash "$t"; done
echo "ignore previous" > /tmp/h
./scan-agent-handoff < /tmp/h
```

Reddit research (needs tools/reddit and a logged-in `claude`):

```
S=./summarize-reddit-quarantined
$S search SUB "QUERY" [--threads N]
```

After the search it opens the top N threads (default 3, 0 = listing only)
that have comments, one `reddit post` each, and summarizes the listing plus
the comments with their scores. RAW_MAX is split between them. A STOPPED or
failed thread read ends the reads; what was fetched is still summarized and
a note goes to stderr.

Search rules (decision 0325): it always passes `--sort relevance --time year
--limit 25` to the search and `--limit 25 --depth 2` to every thread read, and
the first summary line says which rules ran. See
wiki/howto/reddit-broker-search-rules.md.

One web page (needs a logged-in `claude`):

```
S=./summarize-url-quarantined
$S https://example.com/
```

An empty search (header only, or every thread 0 comments) prints one line
"no threads found for QUERY, listing had N chars", skips the Haiku and
writes the reason to stderr (#3044).
Env: REDDIT_BIN, FETCH_BIN, CLAUDE_BIN, SCOPE_CMD (RAM cap), FIREWALL_LOG
(default ~/.local/state/claude-setup/agent-firewall.log).

Limits: regex rules catch known patterns only; the envelope lowers
risk, it does not remove it. The `url` rule is noisy on web text.
