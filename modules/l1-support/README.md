# l1-support

Level 2 (L2) support agent (#172, plan wiki/plans/l1-support-agent.md).
A quarantined Sonnet triages each new user issue: suggests a
priority, links related issues, and answers easy questions. The
main Claude checks every answer; the user reviews on GitHub.

- `triage-issue-with-l1` `[OWNER/NAME]#N`: triage one issue. A say refused because it would hide an open question is a skip (exit 0, text kept in l1-unsent.jsonl, #3713). If the evidence gate refuses the reply, it is posted once more with no line the model wrote: the "I think:" line goes and the answer becomes "No proven answer; back to Claude." A second refusal is logged as not posted (#3565, #3645).
- A new user issue that is a question (`l1_question.py`: question word first, or the title or first body line ends with `?`) runs as `ask` by itself (#480; `L1_ASK=0` off). The log line has `"auto_ask": true`: count those for "L2 answers".
- Triage input also holds the last 40 commit subjects of the code repo (`L1_COMMITS_REPO`, default `PUBLIC_REPO` in board.env; `L1_COMMITS=0` off), wrapped as data and firewall-scanned, so L2 can say a commit already fixed the issue (#174). When the answer names a fixing commit from that list, the reply quotes its line verbatim as "Fixing commit on main: LINE (evidence N)" and drops the model's own lines that name it (#3762). An API failure is logged and triage goes on without them.
- Delegated ticket, `triage-issue-with-l1 ask [OWNER/NAME]#N`:
  says "back to Claude" when it has no confident answer.
- `l1_question.py`: decides if an issue is a question.
- `tests/`: `test_triage_issue_with_l1.sh`.
- `README.md`: this page.

How it stays safe: code (not the model) fetches the issue, the
open issue titles and matching wiki pages. The model runs with no
tools, no files, no MCP and no user hooks (`--restricted`), in an
empty dir under a RAM cap. Input is wrapped as data and scanned by
`modules/agent-firewall`; the answer is scanned too, and any flag
means nothing is posted. A plain script posts one `[L2 support]` comment
through `tools/secretary say --as`; an urgent issue becomes a reminder
for the main Claude right away.

Issues opened by Claude (tag or `by-claude` label, last 24 h, no `[L2` comment yet) are triaged too: `triage-issue-with-l1 pending` lists them, `run-secretary.sh` runs each (#421).
Every agent comment starts `[Ln service]`: `[L2 support]`, `[L2 dispatch]`, `[L4 router]`, `[L1 secretary]`. `tools/board tag L2 support` prints one.

Allowed actions (#1108, #245 phase 5): L2 may only reply (`say`), remind the main Claude (urgent), label (`worker-ok`), set the priority and add one process label (`process_label`, #1245). Each goes through `act()` in the script, which refuses any other kind and appends one JSON line (`at`, `action`, `issue`, `ok`, `detail`, `error`) to `l1-actions.log` in the state dir (mode 600), whether it worked or not. `gh_json` refuses anything but reads. Spot-check: `tail l1-actions.log`.

Process labels (#1245, plan label-processes item 7): when triage runs on a card written by the owner (user or manager) that has no process label, the input also lists each `wiki/processes/*.md` "Use when" line (via `worker_card.load_process`) and the model may answer `process` + `process_why`. Plain code then re-reads the card and, through `act("process_label")`, adds the label and posts `L2: process NAME (why: ...)`. It refuses a name with no process file, a second process label, and any card not written by the owner (card text is untrusted). It never removes a label. The manager spot-checks `l1-actions.log` and removes a wrong label.

Wiki answers (#1257, #245 phase 7): the model names the wiki page its answer comes from (`source`). If that page is one L2 was shown, the reply gets a line `From the wiki: LINK` just before the answer, so a stale answer leads straight to the page to fix. A path L2 was not shown gets no stamp (no made-up citations).

Limits: 30 runs a day (`L1_DAILY_MAX`); skips while the weekly
usage pause is on. `triage-issue-with-l1 capped` exits 0 (and prints why) while either limit holds; `run-secretary.sh` asks it once per tick, skips L2, and logs "L2 skipped today" at most once a day (marker `l2-capped-day` in the state dir). Exit 3 skips are not logged per issue (#461). The backlog of Claude-opened issues is fed at most 2 per tick (`L1_PENDING_PER_RUN`), so a burst of 30 new issues spreads over 15 ticks instead of 4 minutes (#704). A failed or refused post is tried twice, then dropped; the log's `error` keeps the secretary's exit code and the first 300 chars of its stderr (the refusal text), not the command line (#704). Since #2972 a refused say's log line starts at the secretary's `refused: RULE` (120 chars), so it names the rule, and the l1-unsent.jsonl row keeps the full stderr in `stderr`. Log: `~/.local/state/claude-setup/l1.log`
(JSON lines, mode 600).

Exit: 0 posted (or skipped: say would hide an open question), 1 failed or refused (logged), 2 bad usage,
3 skipped (daily cap or usage pause).

Hook: `modules/claude/continuous-work/run-secretary.sh` runs it
for each "new issue" that `secretary collect` reports, after the
relay. Turn it off with `L1=` (empty) in the unit's environment.

## First steps

```
cd modules/l1-support
T=test_triage_issue_with_l1.sh
bash tests/$T
./triage-issue-with-l1 capped
./triage-issue-with-l1 '#1'
L=~/.local/state/claude-setup
tail $L/l1.log
```

Run the test first; `capped` prints why L2 is skipped, if it is.

Env: REPO, GH_BIN, CLAUDE_BIN, SECRETARY_BIN, SCOPE_CMD, WIKI_DIR,
STATE_DIR, L1_DAILY_MAX.

Priority changes (#1268): L2 words a set priority as "Priority none -> P2 (change it any time).", so the user can override, and the reason on its own line "I think: REASON." (#3565). The reason comes from the model field `priority_why`, ASCII only and firewall-scanned; if missing, no "I think:" line. If the evidence gate refuses the reply, L2 posts it once more without the "I think:" line.

Master log (#2978): `triage-issue-with-l1` writes `l1-support.triaged` (level 1 if urgent, else 0 = dropped) and `l1-support.failed` (level 2) lines through `tools/master-log`. A failing writer never stops triage.
