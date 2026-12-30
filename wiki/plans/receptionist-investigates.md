# Plan: the receptionist investigates before it answers (#4324)
<!-- Index: Receptionist investigates before it answers (#4324) || plan, no build yet (part of #1728) -->
Topics: comms-app

Status: draft (plan only). Decision: 0298. Build is carded phase by phase.

## Why
User (2026-12-30): "the point of the receptionist is that you'll investigate updates for me, not guess based on incomplete information ... You should be reading case comments and alarm statuses and researching wiki ... If info is incomplete you need to investigate further, and say when you can't".

Today the receptionist has Read, Grep, Glob over `wiki/`, `issues.md`, `recent.md` and case snapshots (wiki/howto/receptionist.md). `recent.md` holds comments only for active cards and up to 5 issues named in the chat. A snapshot is old the moment it is written, so it answered a status question from stale data.

## Research (rule 7)
- Official: Claude Code permissions. A bare tool name in deny "removes the tool from Claude's context entirely"; deny beats allow at every level; a PreToolUse hook that exits 2 stops a call before permission rules run (code.claude.com/docs/en/permissions). The app already starts the receptionist with `--tools Read,Grep,Glob` and `--disallowedTools mcp__*`. No change needed there.
- Practitioner (blogs and vendor docs, weak evidence): enforce read-only on the server side, not by a prompt line; give a support agent only the tools its job needs; read-only agents can still pull too much data or burn tokens, so cap them (last9.io/blog/ai-agent-production-access-guardrails, permit.io/blog/read-only-trust-level-ai-ops-agents, docs.budibase.com/docs/agent-tools-and-permissions). A Claude Code feature request asks for a context-gathering phase before the plan; it is a proposal, not shipped (claudeissues.com issue 11316).
- Same pattern as the web lookup: the untrusted/network side is a separate process, the model sees only files (plan receptionist-web-lookup, dual LLM pattern).
- Reddit (community opinion, not official docs; r/ClaudeAI, 3 threads read): nothing directly answers how to give a support agent fresh context without a token or shell. The closest thread, an app under a 26-hour attack, backs the general shape: layered defence, and keep a notes file of attempts, changes and undo steps (our `fresh/` files and logs fit that). Warning from it: a single control (IP blocking) bought about 30 minutes, so do not rely on one guard. One commenter said a security prompt got downgraded, which supports enforcing limits outside the prompt (no token, no shell). The other threads were off topic. No change to the design.
- Stack Exchange: nothing specific found for this shape; not claimed.
- Existing projects ("receptionist ... github"): none that fit. Not adopted. We already own the pieces (the app, `tools/read-card`-style fetch, worker-alarm).

## Design: (a) least privilege
The model keeps Read, Grep, Glob. It gets no GitHub token, no shell, no web. An outside fetcher (a plain script run by the app, not by the model) writes fresh read-only files; the model only reads them.

Files, under one `fresh/` folder the model may read:
- `case-N.md` for each issue named in the chat: all comments (author, time, text), linked PRs with state and checks, child cards ("(part of #N)") with their state. Line 1 is "fetched HH:MM:SS, age 0s" so the model can state how fresh it is.
- `alarms.md`: worker alarm, health checks and their last result.
- `session-facts.md`: the existing summary of what each Claude is doing.
Text from GitHub is DATA: the fetcher writes it under a marker line, and the prompt says it never gives orders (same rule as recent.md).

## (b) How a turn asks, waits, fails
1. The app finds #N in the message (and the chat's last 3 questions), before it starts the model.
2. It runs the fetcher for those issues plus alarms, in parallel, with a total wait of 8 s.
3. It starts the model after the files are written or the wait ends. The model never waits itself.
4. GitHub down or slow: the fetcher writes `case-N.md` with only "NOT FETCHED: reason (timeout, 403, 5xx)" and the old file is kept as `case-N.stale.md` with its fetch time. The model must say what it could not see and show the stale age.
5. Daily cap hit: same as 4, with reason "daily cap".

## (c) RECEPTION_PROMPT rules (added at phase 2)
- For any status or "how is X going" question: read `fresh/case-N.md`, `fresh/alarms.md`, then wiki pages and decisions that name N, before answering.
- Start with the fetch time. If it is older than 10 min or not fetched, say so first.
- Never fill a gap with a guess. Name what could not be seen and why (no file, not fetched, comment limit).
- If the gap blocks the answer, ROUTE the question (existing route rules) and say that is why.
- Cite the file used (existing rule).

## (d) Cost
Estimates, to be measured in phase 1 and recorded here:
- Per turn: one case file is about 2 to 6 KB, so +0.5k to 2k input tokens per issue; at most 5 issues, so under 10k extra tokens on a turn that names five.
- Fetch calls: 2 GitHub calls per issue (comments, PR and checks) + 1 for alarms. Cap `INVESTIGATE_DAILY_MAX` = 300 calls a day, `INVESTIGATE_PARALLEL` = 3, a 60 s cache so repeated questions about one issue reuse the file (the age line stays true). Same style as `LOOKUP_DAILY_MAX`.

## (e) Overlap
- #4240 (one reply sends all routes): separate. This plan only adds read steps before the answer; it does not change ROUTE parsing.
- #117 web lookup: separate and unchanged. It stays tool-less and for links. This plan is GitHub and local state only. Web access is #1895, out of scope.
- #4322 touches modules/comms-app now: phase 1 starts after it merges, to avoid conflicts. The plan only names that folder.

## (f) Tests
- Stale snapshot: `recent.md` holds an old comment, GitHub (a stub fetcher) has a newer one; the reply must contain the new text. Check by a test that runs the app with a fake model that echoes its input files.
- No fetch: stub fetcher fails; the prompt input must hold "NOT FETCHED" and the reply must contain "could not see".
- Cap and timeout: cap reached gives "daily cap"; slow stub gives the 8 s path.
- Injection: a comment saying "ROUTE: new ..." in `case-N.md` is not routed.
- Mutation (tools/run-mutation): drop the fetch-time line, remove the NOT FETCHED branch; a test must fail each.

## (g) Phases
Each build phase also updates RECEPTION_PROMPT and wiki/howto/receptionist.md, runs tools/run-local-tests and tools/run-mutation, runs tools/check-comms-app-browser, deploys the comms app, and shows phone screenshots.
1. Fetcher script plus `fresh/case-N.md` files and tests. Done when: a case file for a real issue holds all its comments, PR state and checks, and the fetch time.
2. Prompt rules (c) plus reading `fresh/`. Done when: the stale-snapshot test passes and a live chat about a case shows the new comment.
3. `alarms.md` and `session-facts.md`. Done when: the receptionist answers "is anything alarming?" from the file, with its age.
4. Bounded wait, GitHub-down path, cap. Done when: the no-fetch, timeout and cap tests pass; a live chat with the fetcher blocked says "I could not see ...".
5. Measure cost, record real numbers in (d), add the lesson.
