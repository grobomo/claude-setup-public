# Plan: PII and secret scan before publishing (card #51)
<!-- Index: PII and secret scan before publishing -->

Status: done 2026-12-12 (all 3 parts built 2026-12-07; #222 trimmed the review; part 3 runs locally as a Haiku
hook, see the last progress entry). Approved by user 2026-12-06
(card #51: "all 3 are good with me").

Goal: names, hosts, IPs, keys and tokens never reach a public copy. Found by
code on every push, not by memory (rule 8: publishing = copy + final scan).

## Parts

1. **Deny-list scan** (own script, `tools/scan-for-private-data.py`):
   - Generic patterns: private keys, API tokens, email addresses, IPv4
     outside documentation ranges (192.0.2.0/24, 198.51.100.0/24,
     203.0.113.0/24) and loopback/private ranges used in examples.
   - Private deny-list: one literal per line (provider, hostname, username,
     real IPs). Locally `~/.config/claude-setup/pii-denylist.txt` (never in
     the repo); in CI the Actions secret `PII_DENYLIST`.
   - Runs in `tools/ship` BEFORE the push (catches it before it enters
     history) and as a CI job on every push (catches other routes).
   - Allow-list file in the repo for reviewed false positives.
2. **gitleaks** (part 3 of the card): rule-6 review first, decision record.
   If accepted: a pinned CI step for secret patterns (its rules are better
   maintained than mine); the deny-list stays in the own script.
3. **Haiku diff review** in CI: the diff goes to Claude Haiku with "list
   any personal data". Needs `ANTHROPIC_API_KEY` as an Actions secret
   (user creates it). Report-only first; fail the build only after a week
   of no false alarms.

## Order and checks

1 -> 2 -> 3. Each: tests with planted findings (must fail) and clean input
(must pass); break-it check; changelog row; dependencies.md for gitleaks.

## Open

- Other projects ("all projects"): after this repo works, move the script
  and job into a reusable workflow; list repos from inventory/projects.md.

## Progress
- Part 1 done 2026-12-06 23:13 CST: scanner + tests, tools/ship pre-push gate, CI
  workflow scan-private-data.yml, secret PII_DENYLIST set. First scan
  found the GitHub account name 26 times (URLs, decision 0010): left out
  of the deny-list until the user decides (public as repo user anyway).
- Part 2 at 2026-12-06 23:19 CST: rule-6 review done, decision 0021 proposed (pinned
  gitleaks binary, not the Action). Waiting for the user.
- Part 3 at 2026-12-06 23:19 CST: not built. Per the claude-api guidance, Python code
  uses the official `anthropic` SDK (not raw HTTP), so CI needs a
  pinned SDK install (rule-6 entry) plus an API key only the user can
  create. Model: claude-haiku-5-5. Waiting for the user.
- Also fixed: tools/ship waits for every CI workflow of a commit.
- 2026-12-07 00:45 CST: user said OK to part 2 (gitleaks) and "remove
  username". Account name replaced with USER in all files, added to the
  deny-list (local + CI secret). gitleaks step added (decision 0021
  accepted). Part 3 still waits (SDK + API key question).
- 2026-12-07 04:46 CST: part 3 built LOCALLY (user: no paid API
  credits; keyless WIF login worked but the account has no credits, and
  a second `claude -p` does not fit in RAM). A PostToolUse agent hook
  (Haiku, `if: Bash(tools/ship --plan*)`) reviews the files listed in
  the plan inside the running Claude Code (subscription). tools/ship
  refuses to push without a fresh plan for exactly the same changes.
  Live test: a planted fake name was reported as
  "wiki/privacy-probe.md:2: real person's name" (value not repeated).
  Report-only (Haiku is not deterministic: same input once passed,
  once flagged a labelled test value). The WIF test workflow and its
  repo variables were removed.
- 2026-12-12 CST (#222): the review now reads only the ADDED lines. `tools/ship --plan` also writes `ship-plan-added.txt` next to the plan: `== <path>` headers and `<line>: <text>` for each added or changed line (difflib against the old file, fetched as a raw blob from GitHub). A new file, or a failed blob fetch, lists every line (the safe side). Why: big files (2000+ lines) needed 2-3 review runs per ship. The deterministic scan (`tools/scan-for-private-data.py`) still reads whole files. Tests D1-D3 in `tests/test_ship.sh`, 5r/5v in the work-hooks tests.
