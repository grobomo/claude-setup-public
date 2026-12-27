# 0250: idle-first gate -- the manager feeds idle workers before own work (#3535)
<!-- Index: 0250 Idle-first gate hook || deny-own-work-while-workers-idle.py, part of #1728 -->
Topics: shell-and-scripts workers

Status: accepted, 2026-12-27 (card #3535, planner draft dl-7bd80833, part of #1728). The card named 0248; that number was taken by the time of the PR (tools/next-wiki-number), so this is 0250.

## Context
The user's first priority for the manager is "keep every worker busy" (global rules, #239). tools/worker-alarm already prints idle lines (LOW-SUPPLY, ALL IDLE, NO CARDS, LOW-BUSY), but a line is only text: the manager could read it and go on running tests or editing files itself. A rule the manager must remember fails; a hook enforces it (#1420, same reason as 0-series pipeline hooks, #1597).

## Options
1. Keep the alarm text only. No change; idle workers keep waiting on the manager's own work.
2. Deny all tools while an idle line is due. Too strong: the manager then cannot even read or delegate to fix the idle state.
3. Deny only own work (tests, podman, edits under the repo) and allow the feeding tools (tools/delegate, tools/follow-up, tools/secretary, tools/approve-pr, Read). Release once a delegate row newer than the alarm start and a follow-up still ahead exist.

## Choice
Option 3: modules/claude/continuous-work/deny-own-work-while-workers-idle.py, PreToolUse on Bash, Edit, Write and NotebookEdit. Due = what `tools/worker-alarm show` prints (its own rule: now - first >= threshold, not acked; "shown" is not used, only `check` sets it and the live caller runs `show`). It runs only for calls that are own work. Workers, headless runs and a failing worker-alarm are allowed (fail open, like require-task-line.py: a bug must never stop the manager). Break-glass uses the format of deny-pipeline-actions.py with its own flag file, logged to break-glass.log.

## Why
- Feeding workers is what clears the alarm; the gate never blocks that path.
- The release needs a follow-up as well as a delegate row, so a delegate alone (a note nobody checks) does not open the gate.
- Fail open on a bad state: the alarm is the signal, not a permission system.

## Community opinion
Community opinion, not official docs. Reddit via the broker (#3032), r/ExperiencedDevs "should a tech lead unblock idle teammates before doing their own coding work"; no direct match, related threads only:
- Blocked work should be raised and cleared the same day; sitting blocked for days is the main red flag (strong agreement, top comments 64 and 19 points). Supports gating own work on an idle line.
- Make the unblocking ask small (mock it, cut scope) rather than waiting (strong agreement). Matches allowing tools/delegate and tools/follow-up while gated.
- A tech lead is not a manager; check role and authority first (contested). Not a concern here: the manager role owns the board (decision 0069).
Reddit search link, not reviewed (the broker returned summaries, not thread URLs): https://www.reddit.com/r/ExperiencedDevs/search/?q=unblock+teammates+before+own+work&restrict_sr=1
Stack Exchange: not read (search tools refuse the domain). Search link, not reviewed: https://workplace.stackexchange.com/search?q=manager+unblock+team+first
