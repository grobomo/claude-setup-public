# Plan: GitHub "secretary" queue (card #56; groundwork for #57)
<!-- Index: GitHub secretary queue (#56, draft) -->

Status: done 2026-12-07 (steps 1-5 live, card #56 Done). Approved by
the user 2026-12-07 (#56: "yes"). Channels trial: card #63.

## Problem (seen 2026-12-07)
- New issues not on the board were never seen (#53, #56, #57):
  `board news` only reads cards on the project.
- News arrives as one batch, typed into the TUI; the 00:05 batch sat
  unsent (Enter lost, fixed in wake-idle-claude.sh).
- Nothing records which update Claude has handled, so replies are slow
  or missed when several arrive at once.

## Design
A small local service, `github-secretary`, with a queue file in
~/.local/state/claude-setup/ (SQLite, one row per item).

1. Collect (timer, every 2 min): REST `issues?since=T` and
   `issues/comments?since=T` for the repo: one cheap call each, no
   GraphQL budget. Every new issue -> added to the board (Inbox).
   Every user comment / new issue -> one queue item.
2. Feed one at a time: `secretary next` prints the oldest open item
   (highest priority first, P0-P4 labels from #57) and marks it
   "given". The Stop hook and the wake timer use it instead of
   dumping all news. Claude closes an item with
   `secretary done N "reply"` or `secretary defer N "why"`.
3. Relay: replies go to an outbox; the service posts them to GitHub
   (comment, status move) with retries, while Claude works on the
   next item. If posting fails for 10 min: no new items are fed and
   the Stop hook says so (user's rule on #57: GitHub is the source
   of truth; never continue on local state only).
4. Visibility: `secretary status` = given / waiting / outbox counts;
   the same data later feeds the #57 web app (unread dot, priority,
   last responder).

## Not in scope now
The web app (#57, user: low priority). The queue is its backend.

## Checks before building (rules 6, 7), done 2026-12-07
- Existing projects (web search): mapcli PR #22 (Go; polls issue
  comments, types them into the agent's tmux; also needed "delay
  before Enter key to handle collapsed paste previews in Claude Code",
  the same bug as our 00:05 lost Enter):
  https://gh.r-mj.com/pmarsceill/mapcli/pull/22 . Runloop turn-based
  tutorial: track processed comment ids, poll, feed when idle:
  https://docs.runloop.ai/docs/tutorials/running-agents-on-sandboxes/turn-based-interaction .
  metarelay pushes events instead of polling (needs a public endpoint;
  this server has none): https://dsifry.github.io/metarelay/agents/ .
  None fits as-is (whole agent managers); borrow the patterns.
- Community opinion (Reddit, r/ClaudeAI, "Running 10 Claude Code agents
  24/7", https://reddit.com/r/ClaudeAI/comments/1y82b50/ ): keep it
  simple (tmux, one task at a time); a real job queue that agents pull
  from beats shared inbox files; biggest pain named: "losing track of
  which agent was waiting on me for an answer". Generic advice, not
  firsthand measurements.
- No new dependencies planned: python3 + sqlite3 (stdlib) + gh.

## Tests
Fake gh: new issue off-board -> queued + added to board; two comments
-> fed one at a time; reply relayed; relay failure -> feeding stops.

## Wider research (2026-12-07 03:40 CST, user asked)
Delivery into the session (how an item reaches Claude):
- Claude Code Channels (official, research preview): an MCP server
  pushes `notifications/claude/channel` events into a running session;
  "Events queue into the session and are processed in order"; two-way
  via a reply tool. Custom servers need the hidden flag
  `--dangerously-load-development-channels` (asks for confirmation:
  blocks an unattended start), Node/Bun + `@modelcontextprotocol/sdk`
  (new dependencies, rule 6), and events are "dropped silently" if not
  loaded. https://code.claude.com/docs/en/channels ,
  https://code.claude.com/docs/en/channels-reference
- Monitor tool (built in): a background command whose output lines wake
  Claude. Used by claude-code-tools `github-wake` (waits for an issue
  comment). No new dependencies; lives only as long as the session.
  https://tessl.io/registry/skills/github/pchalasani/claude-code-tools/github-wake
- tmux typing (ours today): works, fragile (lost Enter, fixed 00:33).
Queue side:
- Junior: daemon polls a SQLite job queue every 5 s, spawns `claude -p`
  workers. https://github.com/JHostalek/junior
- tq: interactive jobs one per tmux slot, headless jobs in parallel.
  https://awesome.ecosyste.ms/projects/github.com%2Fmh4gf%2Ftq
- Cyrus: merges events from GitHub, Linear, Slack, Sentry... into one
  time-ordered stream handed to a coding agent (hosted product).
  https://www.atcyrus.com/integrations
- Linear coding sessions / Claude in Slack: hosted; each ticket starts
  a new cloud session (no shared queue, no local rules/memory).
  https://code.claude.com/docs/en/slack
Decision: keep the local queue (one item at a time, GitHub-first
relay); deliver via the Monitor tool first (no new software; plain
stdout), tmux typing as fallback when no session has a monitor;
Channels later as a trial (needs rule-6 review + the hidden flag).

## Rule-6 review: claude-code-tools github-wake (2026-12-07 04:00 CST)
- Source: github.com/pchalasani/claude-code-tools, MIT, ~2k stars,
  created 2025-07-30, pushed 2026-12-06, not archived (GitHub API).
- Code read: claude_code_tools/github_wake.py (475 lines) + SKILL.md.
  Network only through `gh` subprocess (user's gh login); a Unix socket
  in a temp dir for the monitor; a background daemon; no shell=True/eval
  seen. Needs the whole package (click, daemon, store, Codex parts).
- Decision: do NOT install; adapt its pattern (no new dependency):
  the Monitor tool owns one watch command whose output line wakes the
  session; one-shot, re-arm after each event; comment text is untrusted
  data; "a successful registration is not proof of delivery".

## Build steps (user approved 2026-12-07: "yes i like the design")
1. tools/secretary (collect, next, done, defer, relay, status, watch)
   + tests/test_secretary.sh with a fake gh. Break-it each guard.
2. Timer secretary.timer (2 min): collect + relay (no Claude needed).
3. Delivery: `secretary watch` under the Monitor tool (local DB only,
   no network; prints one line per new item; exits before the 30-min
   Monitor limit so Claude re-arms it).
4. Watchdogs (cover every failure):
   - Monitor dead or session restarted: wake-idle-claude.sh types
     "secretary: N waiting" when items wait > 5 min and Claude is idle.
   - collect/relay failing: heartbeat body gets `queue-last-collect`;
     check-heartbeat (GitHub side) alerts if it is > 30 min old.
   - reply stuck in outbox > 10 min: `next` refuses (BLOCKED) and the
     Stop hook shows it.
5. Switch the Stop hook from `board news` (all at once) to one item.

## Rule-6 review: Claude Code Channels for delivery (card #63, 2026-12-07 08:18 CST)
- Needs a Node.js/Bun runtime (not installed: `rpm -q nodejs`) and
  `@modelcontextprotocol/sdk`. RAM: ~140 MB available with Claude
  running (`free -m`), so a second resident runtime is a real cost.
- SDK advisories since 2025-12 (GitLab advisory DB:
  https://advisories.gitlab.com/pkg/npm/@modelcontextprotocol/sdk ):
  DNS rebinding default (CVE-2025-66414), ReDoS (CVE-2026-0621),
  cross-client leak (CVE-2026-25536), OAuth server choice
  (CVE-2026-104850), unbounded request size (GHSA-f897-62hf-6gxq).
  Most hit HTTP transports; a stdio channel avoids them, but the
  pace says "pin and watch closely".
- Custom channels need `--dangerously-load-development-channels`,
  which asks for confirmation (blocks the watchdog's unattended start).
- Decision (Claude, reversible): defer. The Monitor watch + wake
  watchdog already deliver one item at a time with no new software.
  Revisit if Channels leave research preview or the server gets RAM.
