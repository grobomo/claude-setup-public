# Live claude -p run to 70k with a model-written handoff: spike result (#2760)
<!-- Index: Live claude -p run to 70k, handoff written before the stop (#2760) || one real capped run, output and verdict -->

Master plan section 16 (#1728) left two points open after [claude-p-handoff-spike.md](claude-p-handoff-spike.md) (#2735): a live run that grows to 70k, and a good handoff written by the model before the stop. This page records one real, capped run.

Stated result: yes, with one caveat (overshoot, below).

## How it was tested
One logged-in `claude -p` call in an empty temp dir, `--setting-sources local` (keeps the user's hooks out), caps `--max-turns 30 --max-budget-usd 3`, tools `Read Write` pre-approved. The dir holds 12 text files of 700 random lines (about 20k tokens each); the prompt asks the model to read them one at a time. A PostToolUse hook (the same transcript-usage sum as the #2735 spike) acts in two steps:
- first call at 70000 tokens or more: no stop; it returns `additionalContext` telling the model to write `handoff.json` (status, summary, next_step, questions, evidence, pain: the master plan schema) and stop;
- a later call at 70000+ with `handoff.json` present: `{"continue": false}`.

The script was a throwaway in a temp dir (not kept in tools/: one run, no rerun planned); its hook is the #2735 hook plus the two steps above. Command: `tools/keep-output /tmp/s2760/run.sh`.

## Result (2026-12-24, Claude Code 2.1.332)
Kept output: `~/.local/state/claude-setup/kept-output/20261224-142733-aqRsCF.txt`. Pasted unchanged, except long JSON lines cut to 38 columns:

```
claude -p exit: 0
terminal_reason: hook_stopped
subtype: success
num_turns: 7
total_cost_usd: 0.6629762
is_error: False
--- hook log
Read tokens=16376 action=none
Read tokens=38433 action=none
Read tokens=58879 action=none
Bash tokens=79983 action=warn
Write tokens=80619 action=stop
```

(Hook log lines start with `PostToolUse tool=`; cut for width.)

The handoff the model wrote (`handoff.json`, abridged):
- status: continue
- summary: read part1-3 with Read; each ends at line 700; stopped before part4 because each Read added about 25k tokens and cost rose, so it ran `wc -l` on all 12 instead (700 each).
- next_step: start a fresh context at part4.txt, or report 700 for all and say parts 4-12 were counted with wc -l.
- questions: is wc -l good enough for parts 4-12?
- evidence: the paths of part1-3.
- pain: cost per Read rises with context; a bash loop with a variable was blocked as uncheckable.

## Verdict
- Growth to 70k: yes, live. The count went 16k -> 38k -> 59k -> 80k and the warning fired on the first call past 70k.
- Handoff good: yes. All six schema keys, valid JSON, status matches the state, a next step a fresh run can act on, and it states plainly that it changed method (wc -l instead of Read). It was written after the warning and before the stop; the stop came on the Write's own PostToolUse.
- Caveat 1, overshoot: one tool result can add 20k+, so the warning came at 80k, not 70k. The runner should warn earlier (about 60k) or cap tool output size.
- Caveat 2: the model ran Bash (`wc -l`) though only Read and Write were pre-approved; under `-p` a read-only Bash command was allowed. A run's tool policy must come from role hooks, not from `--allowedTools` alone.
- Caveat 3: the model took a shortcut on its own (wc -l) before the warning, judging cost. The handoff reported it honestly, so the next run can see it.
- One run only; the model's handoff quality is not proven across many runs.
