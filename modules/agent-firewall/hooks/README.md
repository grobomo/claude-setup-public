# agent-firewall/hooks: the PreToolUse firewall hook

<!-- Index: agent-firewall/hooks README || the firewall hook file -->

One hook file (#1617, decision 0144).

- `firewall-pretooluse.py`: a PreToolUse hook. Claude Code runs it before WebFetch, WebSearch, Bash and Read and sends the call as JSON on stdin. It denies raw web fetches (use `fetch-url-safely` or `summarize-url-quarantined` instead), denies curl and wget except loopback live checks and the safe tools in `/usr/local/lib/claude-firewall/`, and screens downloaded files before a Read. Any error inside it prints a deny (fail closed).

What calls it: `../install-managed-hooks.sh` copies it (root-owned) to `/usr/local/lib/claude-firewall/`, and the managed settings drop-in from `../managed-settings-firewall.json` tells Claude Code to run it from there. The copy in this folder is the source; it is not run in place.

## How to check it works

- `bash modules/agent-firewall/tests/test_firewall_hook.sh` runs the hook on sample calls and the installer into a temp folder; it ends with all checks passing and exit 0.
- By hand: `echo '{"tool_name":"WebFetch","tool_input":{}}' | python3 -I modules/agent-firewall/hooks/firewall-pretooluse.py` prints a deny.

Master log (#2968): each deny also writes one `agent-firewall.denied` line (level 1, subject = tool name, msg = the short reason, never payload text) through `tools/master-log add`, best effort with a 3 s timeout. It only runs where `tools/master-log` sits in the repo path (the root-owned installed copy has no writer next to it, so it skips). Test: `bash tests/test_agent_firewall_master_log.sh`.
