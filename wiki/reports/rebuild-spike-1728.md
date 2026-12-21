# Rebuild spike: `claude -p` limits and today's baseline (#1746, part of #1728)
<!-- Index: Report: rebuild spike, claude -p limits and baseline metrics (#1746) || Phase 0 of the rebuild master plan #1728 -->

Status: PARTIAL. Everything about how `claude -p` behaves is measured. Real token usage and limit % from our login could NOT be measured (see "Data gaps"). Claude version: 2.1.332. Host: 1 CPU, about 950 MB RAM, 1 GB swap, shared with the other workers.

## Method (read this first)

A `claude -p` started from inside a worker run answers "Not logged in" with zero tokens: the login is not passed down to a child. So every behaviour check ran against a throwaway local mock of the Messages API (`ANTHROPIC_BASE_URL` set to a high port on the loopback address, a dummy API key, the real `claude` binary). The mock streams a fixed reply: one `Bash` tool call (`echo hi`), then the word "done". RAM, CPU, hooks, permissions, caps and schema handling are the real client's. Token counts, cost and model latency are the mock's, so they say nothing about real usage. Small task for every run: "run `echo hi`, then reply done". The scripts (a 100-line mock and a process-tree RSS sampler) were throwaway and are not committed; the method is repeatable from the descriptions below.

Docs used: https://code.claude.com/docs/en/headless (flags, exit codes, permissions, structured output, SIGTERM 143), https://code.claude.com/docs/en/hooks (`continue: false`, events).

## Results

| # | Check | Answer |
|---|-------|--------|
| 1 | RAM/CPU for 1-4 runs | measured, see 1 |
| 2 | Hooks under `-p` | yes, all five fire; headless marker: yes (undocumented) |
| 3 | Handoff at about 70k tokens | yes, with a caveat |
| 4 | Memory scope | yes: loads CLAUDE.md and auto memory, like interactive |
| 5 | `--json-schema` | yes |
| 6 | Run cap | `--max-turns` yes (hidden flag), `--max-budget-usd` yes, `timeout` yes |
| 7 | Permission prompts | no prompt ever blocks; denials are returned to the model |
| 8 | Usage per run | unknown (no login in a child) |

### 1. RAM and CPU per run (1, 2, 3, 4 at once)

Command: `python3 -I meas.py LABEL OUT -- claude -p --output-format json "RUNBASH Run the shell command: echo hi. Then reply with only the word done."` (meas.py runs the command, samples the RSS of its whole process tree every 0.25 s, reads `MemAvailable`, and reports children CPU from `getrusage`). It killed a run if MemAvailable fell under 100 MB; none was killed. Other workers were running at the same time.

| Runs at once | Peak RSS per run | CPU s per run (user+sys) | Wall per run | MemAvailable before | MemAvailable lowest |
|---|---|---|---|---|---|
| 1 | 216 MB | 3.4 | 12.6 s | 402 MB | 284 MB |
| 2 | 222-226 MB | 2.8-3.2 | 11 s | 409 MB | 196 MB |
| 3 | 206-216 MB | 3.8-4.0 | 29 s | 456 MB | 175 MB |
| 4 | 169-172 MB | 4.6-5.3 | 60-65 s | 465 MB | 138 MB |

Reading it:
- One run is about 215 MB RSS and about 3.5 CPU seconds with a mock model that answers at once. A real model call adds wait time, not CPU.
- Free memory drops about 105-110 MB per run (RSS counts shared pages). Four runs left only 138 MB, and per-run RSS fell from 216 to 170 MB: the kernel was swapping (wall time went from 12 s to 62 s). On this host 3 at once is the last comfortable number; 4 works but is swap-bound. Phases 1-4 must not plan more than 2-3 concurrent runs per host, counting the other workers' runs.
- With 1 CPU, wall time grows about linearly with the number of runs: more runs do not finish more work per minute.
- The startup itself (loading hooks, settings, memory) is most of the 3.5 CPU seconds. `--bare` skips it (see 4) but also skips hooks and the login (see docs).

### 2. Hooks under `-p`

Command: `claude -p --settings hooks.json "RUNBASH ..."` with a command hook for each event that appends its stdin and `CLAUDE_*` environment to a log.

- All five fired, in order: SessionStart, UserPromptSubmit, PreToolUse, PostToolUse, Stop. The settings in `~/.claude/settings.json` hooks ran too. Per the headless doc, project `.claude/settings.json` hooks also run under `-p` without a trust prompt; `--bare` turns hooks off.
- Stdin fields (all events: `session_id`, `transcript_path`, `cwd`, `hook_event_name`):
  - SessionStart: `source` ("startup").
  - UserPromptSubmit: `prompt`, `prompt_id`, `permission_mode`.
  - PreToolUse: `tool_name`, `tool_input`, `tool_use_id`, `prompt_id`, `permission_mode`, `effort`.
  - PostToolUse: the PreToolUse fields plus `tool_response`, `duration_ms`.
  - Stop: `last_assistant_message`, `stop_hook_active`, `background_tasks`, `session_crons`, `permission_mode`, `effort`, `prompt_id`.
- Env seen by a hook: `CLAUDECODE=1`, `CLAUDE_PROJECT_DIR`, `CLAUDE_CODE_SESSION_ID`, `CLAUDE_CODE_ENTRYPOINT`, `CLAUDE_CODE_SESSION_ATTENDED`, `CLAUDE_CODE_CHILD_SESSION`, `CLAUDE_EFFORT`, `CLAUDE_PID`, a messaging socket path, and for SessionStart `CLAUDE_ENV_FILE`.
- Headless vs interactive: the hooks doc lists no field for it (`permission_mode` is not one). Observed: under `-p` the client sets `CLAUDE_CODE_ENTRYPOINT=sdk-cli` and `CLAUDE_CODE_SESSION_ATTENDED=0`, even when those two were unset in the parent environment. I could not run an interactive session here, so the interactive values are unknown (probably `cli` and `1`). These variables are not in the docs: treat them as a fragile signal and pin the version.

### 3. Handoff at about 70k context tokens

Command: a `PostToolUse` hook (python, stdin JSON) reads `transcript_path`, takes the last assistant `usage` (input + cache read + cache creation tokens), appends a note line, and when the sum is 70000 or more prints `{"continue": false, "stopReason": "handoff ..."}`. The mock reported 75000 input tokens per turn.
- Result: yes. The run ended after the first tool call: exit 0, `is_error` false, `subtype` "success", `terminal_reason` "hook_stopped", empty `result`. A fresh `claude -p "Continue from notes: ..."` then ran normally with a new `session_id`.
- Caveat 1: the hook reads the transcript, which does not exist with `--no-session-persistence`. In that case my hook failed silently (a hook error does not stop the run) and the run looped until I killed it. A handoff design needs session persistence on, and a hard cap (item 6) as a backstop.
- Caveat 2: no hook input carries a token count; the count comes from the transcript. The stop is checked at hook time (after a tool call), not mid-model-reply.
- Caveat 3: the stop does not say why in a machine-readable way except `terminal_reason: hook_stopped`; the wrapper must read its own notes file to know it was a handoff.
- `--autocompact` (see `claude --help`, "at least 100k tokens") is a separate, built-in alternative; not tested.

### 4. Memory scope per run

Command: `claude -p ... "hello"` with the mock dumping the request.
- Without `--bare`: the first user message holds the project CLAUDE.md found from the working directory upward ("Contents of .../CLAUDE.md (project instructions, checked into the codebase)"), and the system prompt holds the "# Memory" section naming the per-project memory directory (`~/.claude/projects/<cwd-with-dashes>/memory/`) and its MEMORY.md index. So memory is scoped by the working directory, and by the account (home folder): a worker account sees only its own `~/.claude` and the CLAUDE.md of the clone it runs in.
- `--setting-sources project`: CLAUDE.md still loaded.
- `--bare`: no CLAUDE.md, no memory, no hooks, tools reduced to Bash, Edit, Read; system prompt 362 characters instead of 7500; but it needs `ANTHROPIC_API_KEY` (no login), so it cannot be used with our login.
- Not tested: a worker account with no memory directory yet (first run); user-level `~/.claude/CLAUDE.md` (none exists here).

### 5. `--json-schema`

Command: `claude -p --output-format json --json-schema '{"type":"object","properties":{"answer":{"type":"string"}},"required":["answer"]}' "..."`.
- Works: `structured_output` holds `{"answer":"42"}`, `result` holds the same as a string, `subtype` "success", `num_turns` 2. The client adds a `StructuredOutput` tool.
- Failure (model keeps sending a value that breaks the schema): exit 1, `is_error` true, `subtype` "error_max_structured_output_retries", `terminal_reason` "structured_output_retry_exhausted", `result` null, `errors` has "Failed to provide valid structured output after 5 attempts ... must have required property 'answer'", no `structured_output`, `num_turns` 6 (5 retries cost 5 more model calls).
- A schema argument that is not JSON: exits at once, text on stderr (`Error: --json-schema is not valid JSON`), no run.
- Per the doc, a run that ends without valid output has no `structured_output` field: a script must check `is_error` and the field.

### 6. A run cap

Mock model that never stops calling Bash ("LOOP"):
- `--max-turns 2`: works although it is not in `claude --help` (2.1.332). Exit 1, `is_error` true, `subtype` "error_max_turns", `terminal_reason` "max_turns", `errors` "Reached maximum number of turns (2)". It stopped at `num_turns` 3 (one over).
- `--max-budget-usd 0.002`: works. Exit 1, `subtype` "error_max_budget_usd", `terminal_reason` "budget_exhausted", "Reached maximum budget ($0.002)", cost 0.0024 (it stops after the turn that crosses the cap, so the cap is soft). The cost is the client's own estimate from token counts, so it also works with a subscription login in principle, but I could not check that with our login (unknown).
- `timeout 8 claude -p ...`: exit 124 (timeout's own code). `timeout --preserve-status 8 ...`: exit 143 (SIGTERM; the headless doc says SIGTERM gives 143 and ends the turn unfinished with no result). `timeout -k 3 8`: 124. So the 143 in the card is `--preserve-status` or a plain `kill`, not the default `timeout`. Both leave no JSON on stdout.
- Use all three: `--max-turns` and `--max-budget-usd` end with a JSON result (readable error); `timeout` is the only cap that covers a hung process. The doc also lists `CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS` (10 min wait for background work at exit).

### 7. Permission prompts under `-p`

Our user settings set `defaultMode: bypassPermissions`: with them nothing is asked, and a write command ran. To see the other modes I overrode with `--permission-mode` and used a mock reply `touch FILE` (outside the working directory):
- `default`, `acceptEdits`, `dontAsk`, and `default` + `--permission-prompts none`: the tool call is refused at once (no prompt, no hang). The refusal text goes back to the model as a tool result ("needs approval", "no approval surface", or "don't ask mode"); the run goes on and exits 0; the final JSON lists it under `permission_denials`. The file was not created.
- `--allowedTools "Bash(touch *)"` did not help for a path outside the working directories: the path rule still denied it.
- A PreToolUse hook that exits 2 blocks the call the same way (`permission_denials` filled, the hook's stderr goes to the model), exit 0 for the run.
- A read-only command such as `echo hi` needs no approval in any mode.
- So a headless run never blocks on a prompt; the risk is the opposite: a worker silently loses a tool call and still exits 0. Check `permission_denials` in the result.

### 8. Usage per run

Unknown for our login. The JSON result carries `usage` (input, output, cache read, cache creation tokens), `modelUsage`, `total_cost_usd` (a client-side estimate, per the docs), `num_turns`, `duration_ms`. The change in limit % was not readable: no login in a child, and no command that prints the % here. First step for Phase 1: have the router capture the JSON result of one real worker run and store `usage` and `total_cost_usd`.

## Baseline (today's system)

Taken 2026-12-21 about 05:35 UTC. Source: the public repo through `gh pr list`; the private board was not readable by a worker token (404), so card-level numbers are missing.

| Metric | Value | How |
|---|---|---|
| Cards merged per day | full days 12-16 to 12-20: 203, 298, 145, 140, 163 (mean 190 PRs/day); 12-15 and 12-21 partial (46, 5) | `gh pr list --state merged --search "merged:>=2026-12-14" --limit 2500 --json mergedAt`, counted per UTC day. The search returns at most 1000 PRs, so only complete days after the cut are exact; the 7-day total is above 1000. Titles with `#N` name 910 distinct card numbers in those 1000 PRs (PRs, not cards: a card can have several PRs). |
| Median time from Queued to merged | unknown | needs the board's Queued event, not readable. Proxy: PR opened to merged, median 22 min, 90th percentile 441 min (1000 newest PRs). |
| Worker busy % | unknown fleet-wide; this worker about 17 % | `tools/measure-worker-busy --hours 168` prints "no workers in the roster" for a worker account (roster and other workers' logs are the manager's). Own `runs.log`: 77 run starts, 9.8 h from start to end line, over a 56.6 h span. Rough: runs with no end line are not counted. |
| `claude -p` runs per hour | unknown fleet-wide; this worker 1.4/hour (77 runs in 56.6 h) | count of `start` lines in this worker's `runs.log`. 10 of 76 ended lines have exit 143 (a kill or timeout), 13 %. |
| PRs waiting for the manager | 17 open PRs, none draft, age 0 to 18.5 h, median 7.4 h | `gh pr list --state open --json createdAt,isDraft`. Open is not the same as "waiting for the manager" (the router merges green PRs itself); the label that says "waiting" is not visible to this token. |

## Data gaps and how to close them

1. Real usage/limit %: capture one real run's JSON (item 8).
2. Interactive values of the headless markers (item 2): the manager runs `claude` once with the same hook and logs `CLAUDE_CODE_ENTRYPOINT` and `CLAUDE_CODE_SESSION_ATTENDED`.
3. Fleet baseline (busy %, runs per hour, Queued to merged): the manager runs `tools/measure-worker-busy --hours 168` and reads the board's card events.
4. Real memory per run with a real model: expect the same RSS (the client dominates); worth one re-run of the table in 1 with a real call.

## What this means for the rebuild (#1728)

- One run is about 215 MB and 3.5 CPU seconds of client work: at most 2-3 concurrent runs on this host.
- Hooks work under `-p`, so a context-size handoff is possible, but it needs session persistence on and a hook that reads the transcript.
- Always pass `--max-turns` and `--max-budget-usd`, wrap in `timeout`, and read `is_error`, `terminal_reason` and `permission_denials` from the JSON result; a run can fail with exit 0 and no work done.
