# How Claude Code works (#52, step 1)
<!-- Index: How Claude Code works (docs only) || #52 -->

From the official docs only (decided on #52: Anthropic's terms
forbid reverse engineering, so no code write-ups). Read
2026-12-11. Points marked (less certain) came from the cut-off
tail of a long page; re-check before relying on them.

Sources:
- HCW: https://code.claude.com/docs/en/how-claude-code-works
- OV: https://code.claude.com/docs/en/overview
- MEM: https://code.claude.com/docs/en/memory
- HK: https://code.claude.com/docs/en/hooks
- SET: https://code.claude.com/docs/en/settings
- COST: https://code.claude.com/docs/en/costs

## 1. The loop

- The model reasons; Claude Code is the "agentic harness"
  around it: tools plus context management. [HCW]
- Loop: gather context -> act -> verify, repeated until done;
  you can interrupt any time. [HCW]
- Built-in tools: files, search, shell, web, code
  intelligence (needs a plugin), subagents, questions. [HCW]
- Runs locally by default; also cloud and Remote Control.
  Front ends: terminal, VS Code, JetBrains, desktop, web.
  [HCW, OV]

## 2. Context and sessions

- The context window holds: chat history, file contents,
  command output, CLAUDE.md, auto memory, loaded skills,
  system instructions. `/context` shows the split. [HCW]
- Near the limit it auto-compacts (summarizes). Early detailed
  instructions can be lost -> keep lasting rules in CLAUDE.md.
  Steer with `/compact <focus>`. [HCW]
- Skills: only descriptions load at start; the body on use.
  Subagents: own context, return a summary. [HCW]
- Each session starts fresh. Transcripts: JSONL under
  `~/.claude/projects/`. `--continue`/`--resume` reopen the
  same session; `--fork-session` or `/branch` make a new one.
  [HCW]
- Checkpoints snapshot edited files (Esc twice = rewind); not
  git, and they do not undo remote actions. [HCW]

What this explains here: our handoff + fresh-session restart
is the docs' advice in practice --
rules in CLAUDE.md, state in files,
not in chat.

## 3. Instructions and memory

- CLAUDE.md load order, broad -> specific: managed
  (`/etc/claude-code/CLAUDE.md` on Linux), user
  (`~/.claude/CLAUDE.md`), project (`./CLAUDE.md` or
  `./.claude/CLAUDE.md`), local (`./CLAUDE.local.md`). All are
  concatenated. Subfolder files load when Claude works there.
  [MEM]
- `@path` imports (max 4 hops) organize, but do not save
  context. Aim for under ~200 lines per file. [MEM]
- CLAUDE.md is advice, not enforcement: to block something,
  use a PreToolUse hook. [MEM]
- Auto memory: types user / feedback / project / reference;
  first 200 lines or 25 KB of MEMORY.md load at start. [MEM]

## 4. Permissions

- Modes (Shift+Tab): Auto (a classifier blocks risky actions),
  Manual (asks), Accept edits, Plan. [HCW]
- `bypassPermissions` can only be set in user or managed
  settings or with `--permission-mode`, not in project
  files. [SET]

## 5. Hooks

- Hooks run at lifecycle events: shell command, HTTP, MCP
  tool, LLM prompt or subagent. [HK]
- Key events: SessionStart, UserPromptSubmit, PreToolUse,
  PostToolUse, Stop, PreCompact, SubagentStop (full list in
  HK).
- PreToolUse can deny with a reason; exit 0 with no output =
  no decision. [HK]
- (less certain) Stop can "block" (keeps Claude working);
  SessionStart/PreToolUse can add context; PreToolUse can
  rewrite tool input. [HK]

This is how our unattended mode works: the Stop hook keeps the
session going, SessionStart injects the handoff.

## 6. Settings precedence

Highest first: managed -> command line (`--settings`) ->
`.claude/settings.local.json` -> `.claude/settings.json` ->
`~/.claude/settings.json`. List keys like `permissions.allow`
merge across files. Strict JSON. `/status` shows what loaded.
[SET]

## 7. Cost tips from the docs [COST]

- `/clear` between unrelated tasks.
- Lighter model for simple subagents; lower `/effort`.
- Move workflow-only instructions from CLAUDE.md to skills.
- Prefer CLI tools (gh) over MCP servers; disable unused ones.
- Filter verbose output with hooks; send logs/tests to
  subagents.

## Next

Step 2 of #52: survey open-source agents (license, upkeep,
security per rule 6). Not started.
