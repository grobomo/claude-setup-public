# Open-source coding agents vs Claude Code (#52)
<!-- Index: Open-source agents vs Claude Code || #52 -->

Checked 2026-12-11. Scope agreed on #52: license, upkeep and security of four open-source agents, plus a hooks comparison against the official Claude Code docs. No reverse-engineering write-ups of Claude Code were used.

Related: [How Claude Code works (docs only)](2026-12-11-how-claude-code-works.md).

## Summary

- Best hooks match for our setup: **Codex CLI**. It uses the same event names (PreToolUse, Stop, SessionStart...), shell-command handlers and the same deny JSON, so our hook scripts would mostly port.
- **OpenCode** and **Cline** hooks are in-process JavaScript plugins, not shell commands: our bash hooks would need rewriting.
- **Aider** has no hooks, and its last release is from 2025-08.
- No switch recommended now. Claude Code stays; this page is a fallback map if we ever need one.

## License and upkeep

Source: `gh api repos/OWNER/REPO` and `.../releases/latest`, run 2026-12-11 03:50 CST.

```
Agent     License  Last rel.
--------  -------  ----------
OpenCode  MIT      2026-12-09
Codex CLI Apache2  2026-12-11
Cline     Apache2  2026-11-26
Aider     Apache2  2025-08-09
```

- OpenCode: [anomalyco/opencode](https://github.com/anomalyco/opencode) (sst/opencode redirects there), v2.5.1, about 232k stars, pushed today.
- Codex CLI: [openai/codex](https://github.com/openai/codex), rust-v0.177.1, about 138k stars, pushed today. About 30k open issues and PRs.
- Cline: [cline/cline](https://github.com/cline/cline), v4.1.28, about 72k stars.
- Aider: [Aider-AI/aider](https://github.com/Aider-AI/aider), v0.86.0. Last push 2026-05-22, so upkeep has slowed.

## Security advisories

Source: `gh api repos/OWNER/REPO/security-advisories` (published GitHub advisories, 2026-12-11).

- OpenCode: 3 (1 critical, 2 high). All are a local web server reachable from a malicious website: unauthenticated command execution (GHSA-vxw4-wv6m-9hhh), XSS to command execution (GHSA-c83v-7274-4vgp), cross-site package install (GHSA-632h-h47v-g4x4).
- Codex CLI: 1 high, a sandbox bypass in path config (GHSA-w5fx-fh39-j5rw, 2025-09).
- Cline: 3. Two cross-origin WebSocket hijacks of its local dashboards (GHSA-5c57-rqjx-35g2 critical, GHSA-3cj3-hqcr-g934 high). One supply-chain incident: an unauthorized npm publish of cline@2.3.0 with a modified postinstall script (GHSA-9ppg-jx86-fqw7).
- Aider: none published.

**Lesson pattern:** two of the four had a local HTTP/WebSocket server that any website could reach. If we ever run one, do not expose its web UI, and check it binds to localhost with auth.

## Hooks compared

Claude Code (reference): [hooks docs](https://code.claude.com/docs/en/hooks). About 35 events. Handlers: shell command, HTTP, MCP tool, prompt, agent. Blocks by exit code 2 or JSON (`permissionDecision: "deny"`, `decision: "block"`).

Codex CLI: [hooks docs](https://developers.openai.com/codex/hooks) (redirects to learn.chatgpt.com/docs/hooks).
- Events: SessionStart, SessionEnd, UserPromptSubmit, PreToolUse, PermissionRequest, PostToolUse, PreCompact, PostCompact, SubagentStart, SubagentStop, Stop, Interrupt, PreModelRequest, PostModelRequest.
- Handlers: shell command, MCP tool.
- Blocks: exit code 2 or the same `permissionDecision` JSON.
- Files: /etc/codex/hooks.json, ~/.codex/hooks.json, .codex/hooks.json (project hooks run only after you trust them).

OpenCode: [plugins docs](https://opencode.ai/docs/plugins), [server plugins](https://opencode.ai/docs/build/plugins/server).
- JS/TS plugins with hooks such as tool `execute.before`/`execute.after`, permission `evaluate`, session `compaction`.
- Blocks: permission `evaluate` sets `effect: "deny"`.
- Gotcha: names on the event bus (e.g. `session.created`) are not hooks and never fire as hooks ([report](https://github.com/JuliusBrussee/caveman/issues/418)).

Cline: [SDK plugins](https://docs.cline.bot/sdk/plugins.md) (the old hooks page now points there).
- JS/TS plugins: beforeRun, afterRun, beforeModel, afterModel, beforeTool, afterTool, onEvent.
- Blocks: `beforeTool` returns `{skip: true, reason}`.

Aider: no hooks. Nearest: `--lint-cmd`, `--test-cmd`, `--auto-test`, `--auto-commits` ([options](https://aider.chat/docs/config/options.html)).

### Our hooks, mapped

```
Our hook      Codex  OpenCode Cline
------------  -----  -------- -----
SessionStart  yes    plugin   plugin
Stop          yes    event    plugin
PreToolUse    yes    plugin   plugin
UserPrompt..  yes    plugin   plugin
```

"plugin" = possible, but rewritten as JS. "event" = only a notice (V1 `session.idle` on the event bus), which cannot block or make the agent continue.

## Limits of this check

- The Codex event list, OpenCode server hooks and parts of the Claude Code page came from a fetch tool's summary of long pages, not a full read. Check the exact names before porting a hook.
- Reddit (community opinion, not docs), read 2026-12-11 via the quarantined reader (decision 0033): searches in r/ClaudeAI and r/LocalLLaMA found no direct hooks comparison. Recurring themes: "harness" roundups that include OpenCode, Aider, Cline and Codex; auto-compaction that users find unreliable in several harnesses; advice to measure code output, not only token use. Low signal: snippets only, low scores, several promotional posts.
