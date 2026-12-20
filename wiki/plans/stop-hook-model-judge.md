# Plan: Stop hook rules judged by Haiku instead of regex
<!-- Index: Stop hook rules judged by Haiku -->

Status: done 2026-12-15 (judge rules live as modules/claude/continuous-work/stop-rules/*.yaml, 00-judge-canary to 06; I did not re-run the canary). Audited 2026-12-16. Was: built + installed 2026-12-07 01:44; live verification pending (first WAITING stop).
Was: draft (Claude, 2026-12-07). User: "in the past we moved away
from regex matching in favor of having haiku scan the transcript, the
todo list / project board, and then have haiku evaluate each rule".
Trigger: the regex "meanwhile" check blocked twice on a quoted word.

## Facts (https://code.claude.com/docs/en/hooks, read 2026-12-07 via a
fetch agent; partly from page summaries, verify when building)
- Hook types include `prompt` (one model call, input = hook JSON via
  `$ARGUMENTS`, no tools, default timeout 30 s) and `agent`
  (EXPERIMENTAL; subagent with Read/Grep/Glob, up to 50 turns, default
  timeout 60 s). Both return `{"ok": bool, "reason": "..."}`; on Stop,
  ok=false feeds the reason back and the turn continues.
- `model` field: default = Claude Code's background model (Haiku
  class); the alias `haiku` likely works (not stated for hooks).
- Stop input has `last_assistant_message` and `transcript_path`; the
  transcript may lag the current turn.
- 8 blocks in a row end the turn anyway (CLAUDE_CODE_STOP_HOOK_BLOCK_CAP).

## Design
- Rules: `stop-rules.md`, numbered, plain words (e.g. R1 "a WAITING
  reply must not claim work continues after the reply"; R2 "WAITING
  only if nothing unblocked is left on the board/todo"; R3 "questions
  for the user are listed, numbered, at the end").
- Context for the judge, written by the command hook to one file
  (state/judge-context.md): rules, board snapshot (Now/Next/Waiting),
  last 3 user messages. The judge reads it plus `$ARGUMENTS`.
- Judge = `agent` hook, model haiku, timeout 45 s, only meaningful on
  WAITING stops (prompt says: last line not WAITING -> ok at once).
  Returns ok, or the violated rule ids + one-line reason each.
- Command hook keeps the mechanical parts (board news, idle flag,
  board card) and drops the regex claim check.
- Fallback if agent hooks misbehave (experimental): `prompt` hook
  with the context pasted into the prompt by the command hook is NOT
  possible (prompt text is static), so fall back to the command hook
  calling `claude -p --model haiku` only if RAM allows (~200 MB free:
  a second Claude process is risky; measured before trying).

## Tests
- Eval set: ~10 replies (good/bad per rule, incl. the quoted-word
  false positive) run through the judge prompt; must score 10/10
  before going live. Live check: next WAITING stop logs the verdict.

## Open
- Latency on every stop (agent hook up to 45 s): measure; if slow,
  judge only WAITING stops via a matcher if the docs allow one.

## Reuse from the user's hook-runner (USER/hook-runner, read 2026-12-07)
`modules/Stop/1-haiku/stop-analysis-gate.js` + `rules/stop/*.yaml`.
Reuse the design, not the code (it is Node + a local llm-token-proxy
with an API token; this server has neither):
- One rule per YAML file: `name`, `check` (a question for Haiku),
  `action` (instruction if triggered); `_` prefix disables a rule.
- Context: rules + last 8 transcript turns + last message (500 chars)
  + user corrections of the last hour.
- Haiku answers JSON {decision stop|continue, reason, rule_triggered,
  confidence}; analysis written to a file; errors -> pass (fail open).
- Always "block" with "SELF-CHECK [rule]: DONE/CONTINUE - reason" so
  every verdict is visible in the TUI (their incident T667: invisible
  verdicts were ignored).
- Dedup: skip the judge if it already mandated in the last 10 min.
Their rules worth porting: never-ask-permission, todo-awareness,
incomplete-delivery, obvious-follow-up; plus ours: no false
"work continues" claims.
Model access here: the `agent`/`prompt` hook types (no API token or
proxy needed) are the natural fit; to verify first.

## Live check, 2026-12-06 21:45 CST: canary not blocked
A WAITING reply containing the canary marker was not blocked.
Likely cause (from memory, unverified): hooks are read at session
start; the judge was added mid-session (compaction is not a restart).
Docs (https://code.claude.com/docs/en/hooks): agent hooks are
"experimental"; `model` is a valid field, but "haiku" as a value is
not documented there. Next: after the restart in the maintenance
window, repeat the canary; if still silent, run once with
`--debug-file` and look for "hook failed", then try a full model id.
- 2026-12-07 06:05 CST: partial answer: an agent hook with
  `model: "haiku"` does run in this setup (the privacy-review
  PostToolUse hook returned findings, ~04:40). The Stop judge itself
  still needs its own canary.
