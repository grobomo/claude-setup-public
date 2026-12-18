# Processes: runbooks a label gives to a worker

A process is one short runbook for one kind of card. When a card
carries the label NAME and the file `wiki/processes/NAME.md` exists,
that file steers the worker (plan: [label-processes](../plans/label-processes.md), #1238).

## Rules

- File name = label: `deploy.md` for label `deploy`. A label with no
  file is an ordinary label.
- Only the user, the manager or L2 may set the label. One process
  label per card.
- At most 80 lines. A runbook, not a manual.
- Protected path (CODEOWNERS): the manager OKs each change. A worker
  never edits the process of its own card; it proposes the change
  under "## Needs the manager" in its PR.
- A missing or bad file is ignored (no process, one log line).
- Checked by `tools/lint-processes` (run by `tools/run-local-tests`).

## Format

```
# Process: NAME
Version: 3
Use when: one line, for L2
Single: yes
First: no
## Steps
1. Do X.
   Check: how to see it worked.
## Helpers
- `tools/some-script`: what it does
## Limits
- Never do Y.
## Evidence
### Item one
## Done when
- The end state.
```

- `# Process: NAME` is line 1 and matches the file name.
- `Version:` whole number; raise it on every change.
- `Single: yes` = one card with this label at a time.
  `First: yes` = offered before other cards. Both default to no.
- Every section above is required, in any order. Every numbered
  step has a `Check:` line. Each Helper bullet starts with the
  script path in backticks; it must exist and be tracked by git.

## Code

Parser and interface: `process_for(labels)` and
`process_rules(name, now_labels)` in `tools/worker_card.py`.

## Processes

- [deploy](deploy.md): judge a dry run, check a deploy, a failed live check (v1, #1244). Helper: `tools/collect-deploy-evidence`.
