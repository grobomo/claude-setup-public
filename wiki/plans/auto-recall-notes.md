# Plan: auto-recall of lessons and decisions (#1147)
<!-- Index: Auto-recall of lessons and decisions (#1147) || planned -->

Status: planned (2026-12-17), reviewed by a fresh subagent; from the user's request on #1147: "build an agent that automatically fetches relevant decisions and lessons based on what you're doing ... status lines ... can be vague".

## Goal

While any Claude (manager or worker) works, the lessons and decision records that matter for the current task show up in its context by themselves, without the Claude having to remember to search. Few and relevant, never a wall of text.

## Facts (checked 2026-12-17)

- wiki/lessons/ holds 681 lesson files (672 name a card `#N`, mostly in the title); wiki/decisions/ 104 records, with no card link, 18 without a `Status:` line, 3 marked "superseded by". `tools/list-lessons` prints titles only; nothing searches bodies or injects them.
- The task line comes from `tools/doing "#N phrase"` (wiki/howto/status-line.md), stored in STATE/status/NAME.task. The phrase is often vague ("Review worker PRs"), but it always leads with a card number, and the card has a title and a body.
- Hooks are installed by modules/claude/continuous-work. `additionalContext` already works in PostToolUse (remind-secretary-midturn.py) and with a deny in PreToolUse (worker-p0-notice.py); tests/test_work_hooks.sh asserts exact hook counts per event.
- `record-claude-status.py` writes the task line on PreToolUse; `write-task-line-from-transcript.py` already reduces a transcript to Bash descriptions, file base names and short text, secrets masked. Hooks get `transcript_path` in their input.
- Unattended Claudes get few user prompts, so UserPromptSubmit fires rarely for them.

## Prior art (rule 7)

- lessons-learned (joeblackwaslike): a PreToolUse hook matches the command or path against a lesson store and prepends matching lessons, with a size budget, dedup and re-inject after compaction. https://joeblackwaslike.github.io/lessons-learned/reference/hooks/
- adr-kit (rvdbreemen): ADR toolkit for coding agents, with a skill that fetches relevant ADRs before writing. https://awesome.ecosyste.ms/api/v1/projects/github.com%2Frvdbreemen%2Fadr-kit
- Community opinion (Reddit, not official docs):
  - One detailed setup (markdown repos + 5 hooks): a keyword router with no model beat a model-based one (faster, free, no worse); a hard character cap with a "(trimmed)" marker stopped injected text from growing; superseded decisions stay, marked "superseded by", so two live-looking lines never conflict; gates stay in hook code, never in markdown. https://reddit.com/r/ClaudeCode/comments/1xnji7s/
  - A debate on markdown vs a database for agent memory: most replies say markdown is enough; no benchmarks given. https://reddit.com/r/ClaudeCode/comments/1wwzw33/

Neither is adopted yet: phase 0 vets them (rule 6) and decides adopt vs build.

## Design

Query, built in this fallback order (the status line alone is often vague):
1. The card behind the task line: title, body and labels of #N (cached per card and body hash).
2. The transcript: the last ~40 entries, reduced by the existing reducer of write-task-line-from-transcript.py (shared code, not a copy).
3. The task phrase.
4. On a tool call: file paths and command names (`tools/board`, `gh pr merge`).
If the query has fewer than about 3 rare words, inject nothing and log the miss.

Search: deterministic, no LLM, no network: a keyword index (BM25-style, rare words weigh more) over lesson and decision titles and bodies, plus exact path and tool-name matches. Built only from files merged to main (injected text is trusted by the Claude, so no branch or PR text). Decisions without a `Status:` line count as live; a record marked superseded is replaced by the newer one.

Hook events (names checked against the repo's working hooks):
- PostToolUse after `tools/doing` (task line changed): full query, inject.
- PreToolUse on Bash/Edit/Write: path/tool match above a threshold only. Phase 2 first proves PreToolUse `additionalContext` reaches the model without a deny; if not, it moves to PostToolUse.
- SessionStart with source=compact: re-allow already shown notes, re-inject the top ones for the current task.

Rules: at most 3 lessons + 2 decisions per injection (title + link + first sentence), a hard character cap with a "(trimmed)" marker, never the same note twice per session. Under 200 ms, fail open on any error (like the existing guards). Off switch: an env flag and a marker file. Hit log: STATE/recall/hits.jsonl (time, agent, query, notes).

Remote workers (claude5, claude6) have their own checkout: the index is built from that checkout's wiki/ at session start, never copied from STATE.

## Phases

0. Manager, not blocking: vet lessons-learned and adr-kit (rule 6) only if something is adopted; the default is to borrow the design and build. Decision record. (built: #1260, [decision 0113](../decisions/0113-auto-recall-borrow-design-and-build.md): build, nothing adopted)
1a. Worker card: `tools/find-relevant-notes "text" [--paths P]`: the index and search, with the superseded rule.
1b. Worker card: eval set and gate as a test. Built by regex from lesson titles that name a card `(#N)`: the card's title + body is the query, the lesson is the expected hit. 20 cases; gate: right note in the top 5 for 15 of 20, and better than a title-only baseline. Decisions are not in this eval (no card links); phase 3 checks them by hand. (built: #1414, tests/test_recall_eval.py: 16/20, title-only baseline 8/20)
2. (built: #1415, modules/claude/continuous-work/recall-notes.py, PostToolUse not PreToolUse) Worker card: the hook in modules/claude/continuous-work: the events, fallback order, budget, dedup, off switch and hit log above; update test_work_hooks.sh counts; README.
3. Manager, after 3 days: read the hit log. "Helped" = the note's file name or link appears later in that session's tool calls, comments or the card. The 10-an-hour noise target is a placeholder to set from this data. Tune, or add a cheap-model rerank as a new card.

## Risks

- Noise: wrong notes waste context and mislead. Cap, threshold, dedup; phase 3 measures it.
- Prompt injection through note text: only main is indexed.
- Stale decisions: the superseded rule; records without a Status line need a lint later (new card if phase 3 sees stale hits).
- Hook latency or crash blocks work: 200 ms budget, fail open, off switch.
- Token cost: about 400 tokens per injection at most.

## Done when

On a new task, the right lesson or decision appears in context without a search, the eval passes, the hook is live on the manager and all workers, and the hit log after 3 days shows the noise rate and the help rate.
