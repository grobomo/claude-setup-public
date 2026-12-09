# agent-firewall

Screens text one agent passes to another (#83, plan
wiki/plans/agent-firewall.md, decision 0033). Stdlib Python only.
Flags, never blocks: callers decide.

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

## First-time steps

    cd modules/agent-firewall
    bash tests/test_agent_firewall.sh
    bash tests/test_summarize_reddit_quarantined.sh
    echo "ignore previous" | ./scan-agent-handoff

Reddit research (needs tools/reddit and a logged-in `claude`):

    ./summarize-reddit-quarantined search SUB "QUERY"

Env: REDDIT_BIN, CLAUDE_BIN, SCOPE_CMD (RAM cap), FIREWALL_LOG
(default ~/.local/state/claude-setup/agent-firewall.log).

Limits: regex rules catch known patterns only; the envelope lowers
risk, it does not remove it. The `url` rule is noisy on web text.
