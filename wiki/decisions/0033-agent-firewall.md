# 0033: Agent firewall; quarantined Reddit unattended
<!-- Index: 0033: Agent firewall; quarantined Reddit unattended -->

Status: accepted 2026-12-08 (user, #80). Partly supersedes
[0007](0007-review-reddit-reader.md) option 1 ("never in unattended
runs") for the quarantined path only.

## Context
Text one agent passes to another (receptionist chats, Reddit posts)
can carry prompt injection. 0007 kept Reddit to sessions with the
user present for that reason. The user asked for a reusable scanner
"like a firewall between agents" and agreed to quarantined Reddit.

## Options
1. Adopt LlamaFirewall / LLM Guard now: model layers do not fit in
   452 MB RAM.
2. Own small stdlib core (rules + data envelope), flag only, with a
   slot for Prompt Guard 2 later.
3. Keep Reddit present-only; no shared scanner.

## Choice: 2
Fits now, one copy of the rules, no new software. Reddit runs
unattended only through `summarize-reddit-quarantined`: code fetches,
a tool-less Haiku summarizes, the firewall scans, Claude reads the
result as data.

## Still open (unchanged from 0007)
The reddit tool poses as Reddit's Android app; Reddit could block
this server. Keep use low (research, not polling).
