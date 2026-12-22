# 0174: The agent firewall after the rebuild: hub ingest wraps, managed hook stays outside the role table
<!-- Index: 0174 Agent firewall after the rebuild || hub ingest wraps outside text once; 0144 hook not in the role table (#2092) -->
Topics: security
Status: proposed (card #2092, part of #1728; the manager reviews this draft)

## Context

The user asked (#2092): "Are there changes to agent firewall or security guard after rebuild?" The rebuild plan (wiki/plans/rebuild-master-plan.md) did not name the agent firewall (decision 0033); its only firewall lines were about a network rule for Apple's push service. Today each tool that passes outside text on calls agent_firewall.wrap itself: the comms app wraps GitHub text and chat hand-offs (modules/comms-app/serve-comms-app.py). The managed firewall hook (decision 0144) is still proposed, not installed. RC3 of the plan turns hooks into one dispatcher with a per-role policy table; a firewall hook folded into that table could be turned off by one role entry.

## Options

1. Leave it to each caller, as today. Simple, but a new role or tool can forget to wrap.
2. Wrap once in the hub ingest step, before any role reads the text. One place to test.
3. Put the firewall hook in the per-role table. Flexible, but a role entry could disable it.
4. Keep the 0144 hook in managed settings, outside the table.

## Choice

Options 2 and 4:
1. The agent firewall stays, unchanged in what it scans (modules/agent-firewall/).
2. The hub ingest step wraps every outside text (GitHub comments, chats, web pages, files from other agents) with agent_firewall.wrap once, before any role reads it. Callers stop wrapping by hand.
3. The 0144 managed hook stays outside the per-role dispatcher: managed settings, root-owned, the same for every role.

## Why / limits

- One wrap point is one test: "a chat with an injection line reaches the secretary task wrapped and flagged" (a Phase 5 card).
- Managed hooks cannot be disabled from user or project settings (decision 0144 cites the Claude Code settings docs), so keeping the hook there keeps that guarantee; a role table is user-owned data.
- Limit: text that enters outside the hub (a session started by hand, 6.13) is not wrapped by ingest; the 0144 hook is the guard there.
- Installing the 0144 hook still waits for the user's yes.
