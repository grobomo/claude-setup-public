# Plan: agent firewall (#80)
<!-- Index: Agent firewall between agents (#83) || built -->

Status: done 2026-12-08 (accepted by user #80). Community check (r/ClaudeAI, titles only): isolate untrusted text, scope credentials, disable unused MCP -- matches this design. Decision:
[0033](../decisions/0033-agent-firewall.md).

## Ask (user, #80)
"a reusable security scanning service for agentic work before it's
passed to another agent. Like a firewall between agents". Also: scan
Haiku chat transcripts for malice and treat them only as data; allow
quarantined Reddit research unattended.

## Existing projects (web search 2026-12-08)
- Meta LlamaFirewall + Prompt Guard 2 (22M / 86M classifier models).
- Protect AI LLM Guard (DeBERTa 184M); Gorget (maintained fork, ONNX).
- Vigil, Prompt Guardian, IPI-Scanner (smaller / less active).
All model-based layers need more RAM than this server has (452 MB).
So: own small core now, with a slot for Prompt Guard after the RAM
upgrade (rule 6 review first). No new software now.

## Design: modules/agent-firewall/
Layers (each optional, all flag-only; user: "flag only for now"):
1. Rules: regex checks (moved from comms-app SCREEN, one copy).
2. Envelope: wrap text as data with a random boundary token, so the
   text cannot fake the closing marker.
3. Later: Prompt Guard 2 22M classifier (after RAM upgrade).

Files:
- `agent_firewall.py`: library, stdlib only: scan(), wrap().
- `scan-agent-handoff`: CLI. stdin -> JSON verdict; `--wrap` prints
  the envelope; `--log FILE` appends flagged lines; exit 0 (flag
  only); `--strict` exits 3 on SUSPECT (for later use).
- `summarize-reddit-quarantined`: code (not an LLM) fetches Reddit
  with the reddit tool; Haiku with NO tools summarizes the raw text;
  firewall scans raw text and summary; prints the wrapped summary +
  flags. A hijacked Haiku can only spoil a summary I read as data.

## Steps (test each, break it on purpose)
1. Library + CLI + tests.
2. comms-app imports the library (remove its copy); its tests pass.
3. Reddit quarantine script + tests (offline: fake reddit output).
4. Decision 0033 accepted; first real use: community check for this
   module (rule 7). Inventory, changelog, lessons, README.
