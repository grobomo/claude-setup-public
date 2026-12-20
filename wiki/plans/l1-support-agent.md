# Plan: L1 support agent (#172, #174)
<!-- Index: L1 support agent (#172) || built (L1 = now L2) -->

Status: done 2026-12-14 (#172, #174). Built as modules/l1-support/triage-issue-with-l1 (now called L2, see level-rename.md).

Ask (user, #172): an agent that triages new issues, flags top-priority ones to me, and answers easy ones. Sonnet; works through the secretary like I do; every action logged on GitHub and checked by the agent firewall. Follow-ups: "a) post, I check" (L1 posts easy answers itself, the user reviews), and I may delegate tickets L1 can handle.

## Research (rule 7)
- GitHub: PRism, Dupliket, repo-assistant all need an embedding service or API key; with about 30 open issues, plain titles in the prompt are enough.
- Reddit: no firsthand reports on triage bots, so a human stays in the loop (user checks posted answers).

## Design
Reuses the quarantine pattern of `modules/agent-firewall/summarize-reddit-quarantined`:
- `claude -p --restricted --model sonnet --tools "" --strict-mcp-config` in an empty dir, inside a memory-capped systemd scope. No shell, no files, no MCP: it can only read what we pass in.
- Input (wrapped by `agent_firewall.wrap` as data): the new issue with its last 6 comments, open issue titles, and up to 3 wiki pages whose names match the title words. Plus the last 40 commit subjects (short sha, first line) of the code repo, read through the GitHub API because the working tree is not a git checkout (#174). Only `answer` may cite the short sha of a commit that already fixed the issue; `related` stays issue numbers. A failed API call is logged (`"mode": "commits"`, not a model run) and triage goes on with `(none)`. `L1_COMMITS=0` turns it off.
- Output: JSON `{related, priority, urgent, answer|null}`, scanned with `agent_firewall.scan`; any flag -> not posted, logged, I get the item.
- A plain script (not the model) posts one `[L1]` comment via `tools/secretary say`. Priority is only suggested; an urgent one becomes a `secretary remind` due now, so I get it on the next hand-over.
- Delegation: `modules/l1-support/triage-issue-with-l1 ask '#N'` lets me hand L1 an answer-only ticket; same path, same limits.
- Limits: 20 runs/day; skips while the weekly usage pause file is set (same file the Stop hook uses).
- Log: every run (issue, flags, posted or not) in `~/.local/state/claude-setup/l1.log`; the comment on GitHub is the audit trail.

## Trigger
`run-secretary.sh` (every 2 min) runs it for each new issue that collect reports, after the relay so it never delays my replies. Comments do not trigger it; L1's own replies carry the [claude] mark, so they never loop.

## Tests
- Fake claude binary: posts [L1] comment on valid JSON; refuses on firewall flag; refuses on bad JSON; respects daily cap and usage pause; urgent goes to queue top.
- Hook tests in `test_run_secretary.sh`: new issues only, repo prefix kept, failure logged, off switch, runs even if relay failed.
- Mutants caught: no output scan, no cap, no usage pause, no priority check, no urgent remind; hook: any ref, no prefix, failure sets rc, gate on relay.

## Undo
Disable the hook line in run-secretary.sh; remove module.
