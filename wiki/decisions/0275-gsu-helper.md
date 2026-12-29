# 0275: gsu helper agent explains runs, display only, with a fixed flag list (#3990)
<!-- Index: 0275 gsu helper: no-tool claude -p, hash-bound input, deterministic flags -->
Topics: security

Status: accepted, 2026-12-29. Part of #1728. Plan: [gsu-helper](../plans/gsu-helper.md).

## Context
The user types yes to gsu runs that act as root, often without reading every line. An explainer helps, but an LLM reading a Claude-written steps file can be steered by comments in it.

## Options
1. No helper. Safe, but the user consents with less understanding.
2. LLM helper only. Easy, but a planted comment can make it call a risky step safe.
3. LLM helper (no tools, normal user, hash-bound input, display only) plus a deterministic flag list in gsu that the LLM cannot remove.

## Choice
Option 3.

## Why
Prompt-level defenses alone do not stop injection (IBM, prevent-prompt-injection; CaMeL arXiv 2503.18813); comment injection works on weaker models (Cloudflare Cloudforce One, April 2026). Keeping the LLM out of control flow and making the risky-step flags deterministic keeps the worst case at "a misleading summary next to correct flags". Sources and phases: the plan.

## Review findings
A fresh subagent reviewed the plan (8 findings, 3 high). High: pinned files were not covered; the helper ran as the plan's author; a pattern denylist is easy to dodge. Fixes accepted: cover pinned files, a dedicated no-login helper user, an allowlist with an "unclassified" flag. All findings and fixes: the plan, "Review changes".
