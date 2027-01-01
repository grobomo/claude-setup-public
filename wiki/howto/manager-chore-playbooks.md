# Manager chore playbooks (#4686)
<!-- Index: Manager chore playbooks || one generated page per by-hand chore kind: steps, why, automation key (part of #1728) -->

Why: the user (2026-12-31): there is no documentation about what the manager does and why, so it is hard to automate the by-hand work later. A chore closed by defer, approve-pr or answer-flag left no record.

Run: `tools/write-chore-playbooks --dir MANAGER_PROJECT_DIR` writes `wiki/howto/manager-chores/KIND.md` (5 kinds). Point --dir at the manager project only. Stop hook: `tools/write-chore-playbooks --missing --dir D` prints each kind with calls in the window but no page or no `Automation:` line, exit 1.

Method: a Bash command matching a kind regex is one call; calls under 10 min apart are one episode. Text and steps come from the KINDS table in the tool; only counts and minutes come from transcripts, so no transcript text is copied (no PII risk).

Stop hook command (#4692): `tools/chore-playbooks-stop-hook --dir D` reads the hook JSON, blocks once with the --missing output, and does nothing when stop_hook_active is true.

Not done (split, no card filed yet: a worker token cannot create board cards, so the manager files these four): (1) a daily PR job on the manager host; (2) the hook command in the manager's private settings; (3) regenerating the 5 seed pages with real counts from the manager transcript (not readable from a worker clone, so the seed pages show no counts yet); (4) episode text capture (the manager's own "why" between calls) with sanitizing. Card numbers go here when filed.

Test: `tests/test_write_chore_playbooks.sh`.
