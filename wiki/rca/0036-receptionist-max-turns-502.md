# 0036: receptionist chat turn fails as a bare 502 "exit 1" at the turn cap
<!-- Index: RCA 0036: receptionist turn out of tool turns shows 502 "exit 1" with no reason (#4028) -->
Found: 2026-12-29 CST, by the planner, from card dl-0d5e08ec (part of #1728). Fix: not yet; follow-up card below.

Evidence key: [card] = numbers the planner read in the private comms-app logs (this worker cannot read them, so they are quoted, not re-checked); [code] = checked in this clone; [spike] = a real claude 2.1.332 run recorded in wiki/reports/rebuild-spike-1728.md.

## Symptom
- [card] POST /api/chat answered 502 after 53953 ms at 00:17:25 CST on 2026-12-29. The log line and the chat said only `receptionist failed: exit 1`.
- [card] 1 of 227 sends since 12-22 failed this way (0.4 percent). About 33 s passed between the POST and the claude start.
- The user saw no reason and no hint to retry.

## Timeline
- 12-22 to 12-29: 227 sends, one failure.
- 12-29 00:17 CST: the failure. Found the same day from the planner's log read.

## Cause chain (5 whys)
1. Why 502? The handler returns 502 when the JSON has no `result` key ([code] modules/comms-app/serve-comms-app.py:1632-1636).
2. Why no `result`? [card] The turn made 6 tool calls (5 Grep, 1 Read) and stopped. The run is capped with `--max-turns 6 + number of pictures` ([code] serve-comms-app.py:1609). A real run that hits the cap exits 1 with `is_error` true, `subtype` "error_max_turns", `terminal_reason` "max_turns" and an `errors` text "Reached maximum number of turns (N)"; it carries no `result` text [spike]. The cap is soft: it stopped one turn over [spike].
3. Why did it use up the turns? The prompt tells the model to "Grep all files here" before answering and "Never say you have not checked something: check it" ([code] serve-comms-app.py:288-291). [card] This turn also carried server updates and a two-part question, so it needed more searches than 6. The model has no instruction to answer from what it has when turns run low.
4. Why "exit 1" and nothing else? `chat_error` (serve-comms-app.py:1215-1226) reads only `result` from the JSON, else the last stderr line. A cap run has neither (the reason sits in `subtype` and `errors`, which it ignores), so only `exit 1` is left.
5. Why does the user get nothing? The 502 path is a generic failure: no retry hint, no partial answer, although the JSON still holds `session_id` and the work done so far.

## Why tests missed it
No test fakes a run that ends with `error_max_turns`; the existing chat tests return either a `result` or a crash. (Check before the fix: grep tests/ for error_max_turns shows only runner and role-agent tests, not comms-app.) Other code already treats this subtype as a normal outcome: modules/runner/run-task:202 (#2787) and modules/claude/role-agents/run-role-agent.py:340. The chat path never got the same handling.

## Why nobody noticed sooner
Nothing counts /api/chat 502s or groups them by cause, and a rate of 0.4 percent is easy to miss. The 502 looked the same as a crash, a timeout or an auth error.

## Options (research, rule 7)
Official: the headless page (code.claude.com/docs/en/headless) shows capturing `session_id` and continuing with `--resume`; `--max-turns` is documented only as a cap. The docs do not describe the error payload; a docs issue says so (claudeissues.com/issue/41265).

A. Resume the same session once, no tools, and ask for the answer from what it found. Keeps the work already paid for (the JSON has `session_id` and cost). Comms-app already does one such follow-up for the title (#3880), so the pattern exists. Cost: one more call, about the price of a short turn. Risk: a resumed run may ignore its cap (claudeissues.com/issue/3286, CLI 1.0.44; not checked on 2.1.332), so the follow-up needs its own `--tools ""` and timeout.
B. Raise the cap (6 -> 10). One-line change, but only moves the edge: the prompt still asks for open-ended searching, and each extra turn adds seconds to a 54 s turn. Community advice (claudcod.com/blog/claude-code-max-turns, developertoolkit.ai fix runbook) is to set `--max-turns` as a guard and also a budget cap, not to raise it until failures stop.
C. Name the subtype in `chat_error` ("ran out of tool turns (error_max_turns)"). Tiny, makes logs and counts honest. Does not help the user by itself.
D. Show the user a clear message ("I ran out of search steps; tap send again or ask one part at a time"). Cheap; user still pays a manual retry.

Community opinion (not official docs; Reddit checked via the broker: r/ClaudeAI query "claude -p --max-turns reached error_max_turns no result, how do you recover or resume" found no threads): the web results above are blog and issue-tracker posts, which agree that a cap run exits non-zero without a result and that the usual recovery is `--resume` with a follow-up prompt. One source notes `is_error` was false on older versions (fixed in 2.1.88 per a changelog entry), so test on `subtype`, not `is_error`.
Github search pass: no ready project found that wraps this; the repo's own run-task handling (#2787) is the closest pattern to copy.

## Recommendation
Do A plus C plus D as one change: on `subtype == "error_max_turns"` with a `session_id`, resume once with no tools and a prompt "Answer now from what you found; say what you did not get to"; if that also fails, return 502 with the text from C and the retry hint from D. Leave the cap at 6 (B is a guess without data).

## Follow-up card (to open after this merges)
"Receptionist: recover from error_max_turns" - change serve-comms-app.py (chat_error, the 502 branch near line 1632, one more run_turn call) and add a test that fakes a run returning `{"subtype":"error_max_turns","is_error":true,"session_id":...}` with no `result`, once with a good resume (expect 200 and the answer) and once with a failing resume (expect 502 naming the cap). Plus a counter of /api/chat 502s by cause. Do it once serve-comms-app.py has no open PRs.

## Prevention
- Test for the cap run: the follow-up card.
- 502 counter by cause: the follow-up card.
