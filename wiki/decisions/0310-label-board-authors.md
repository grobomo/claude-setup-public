# 0310: Label board items by author with a rule tool
Topics: board-and-github
<!-- Index: Label board items by author || by-user, by-claude, author-unsure; rule tool, daily job (#3084) -->

Status: accepted (#3084; manager answer on the card).

## Context
All posts use one GitHub account, so the author field cannot tell the user from Claude. The user wants all-time counts. Only `by-claude` exists today.

## Options
1. Hand-label every item: slow, and nobody should read the board by hand.
2. A rule tool on the "[L4 ...]" tag and text, with an "unsure" label for the rest.
3. An LLM judge per item: costs tokens on about 4400 items, and the answer is not repeatable.

## Choice
Option 2: `tools/label-board-authors`. Dry run by default; `--apply` creates missing labels, labels, and posts the counts once on the card.
- Labels: `by-claude` (existing), `by-user`, `author-unsure`.
- Claude: title or body starts with an "[L4 ...]" tag, a branch named `claudeN/...`, or Claude-only text (a "## Plan" or "## How to test" heading, a Co-Authored-By Claude line).
- User: none of those, and a short plain body (280 characters or less, no headings, code fence or table).
- Unsure: everything else. Never a guess.
- An item with any of the three labels is skipped.
- A daily clock user job runs it with `--apply`, so new items are labelled too.

## Why
Rules are cheap, repeatable and testable on fixtures. The cost is that a long user post lands in "unsure"; that is the honest answer. A later card can add a judge for the unsure set only.
