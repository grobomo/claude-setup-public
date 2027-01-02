# 0354: end the manager session at a task boundary
<!-- Index: Decision 0354: restart at a task boundary || #5018 -->
Topics: deploy-and-services

Status: accepted (#5018)

## Context
The manager session finished a task, then kept working in the same session for about 3 h and compacted again. The restart ask (token and compaction triggers) sat behind the secretary items branch and starved. The Claude Code docs advise /clear between unrelated tasks so the next task does not pay for the old history (#4987).

## Options
1. Only the token and compaction triggers (status quo): fires inside a task too, but late and starved by items.
2. Restart at every stop: a restart re-reads the start hook output and base instructions, so small sessions lose.
3. Restart when the task line closes and the context is over a mark, checked before the items branch.

## Choice
Option 3, next to the old triggers. Closed = the task line is empty or the admin card (tools/doing "" makes it). Fires when this session saw a real task line that is now closed (open secretary items do not block it; they stay on disk), or when the line is closed, no task was seen, and the secretary queue is empty. Mark: 40000 tokens (TASK_BOUNDARY_TOKENS, 0 = off). Never twice within 10 min (also from the last restart stamp). It is a block with a handoff-and-restart ask, like the firm ask: the hook cannot write the handoff itself, Claude must.

## Why
A task-line change is the one boundary a hook can see without reading the chat. The 40000 mark is an estimate, not a measurement: session files of the manager are not readable from a worker. Step 1 of the card (measure the restart cost) stays open: tune the mark from the manager's own start output size.
