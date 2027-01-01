# modules/claude/continuous-work/stop-rules: Stop judge rules (#2471)
<!-- Index: stop-rules README || the yaml rules the Stop judge checks each reply against, how to add and test one -->

Rules for the Stop hook judge (an agent hook on Haiku, set up by ../install-continuous-work.sh). When Claude ends a reply, the judge checks it against every rule here and blocks the stop with the rule's action if one is broken. Part of #1728. The parent README is ../README.md.

Who reads them: the judge cannot list a folder, so ../write-stop-rules-bundle.sh joins every `*.yaml` into one file, `~/.local/state/claude-setup/stop-rules.txt`, which the judge reads. The installer and ../show-session-facts.sh run it.

## Files
- `README.md`: this page.
- `00-judge-canary.yaml`: health check; a reply with the word JUDGECANARY must be blocked, so no block means the judge is not running.
- `01-no-false-continuation.yaml`: a reply that stops while claiming Claude keeps working.
- `02-unblocked-work-left.yaml`: a stop while the board has a card in Now or Next that does not need the user.
- `03-never-ask-permission.yaml`: asking permission for something already asked for or approved (security-boundary changes may still ask).
- `04-incomplete-delivery.yaml`: a stop after only some parts of a several-part request, without listing the rest.
- `05-questions-at-end.yaml`: a question to the user that does not end the reply as a short numbered list.
- `06-board-matches-work.yaml`: a stop while the board still shows cards in Now that are not running, with its listed exceptions.

## Checks in code, not here
The skeptic checks (agreement without a tool call, research without `Checked:`/`Dissent:`) need the transcript, which the Haiku judge cannot read, so they run in `../skeptic_stop.py` from the Stop hook (#4715). Test: `bash ../tests/test_skeptic_stop_rules.sh`. The Stop hook runs `../skeptic-check.py` first, a second check of the same kind (#4709, decision 0335). Test: `bash ../tests/test_skeptic_check.sh`.

## Add a rule
1. New file `NN-short-name.yaml` with three keys: `name`, `check` (a yes/no question for the judge; yes = broken) and `action` (what Claude must do then).
2. A name that starts with `_` is disabled: the bundle skips it.
3. Run `sh ../write-stop-rules-bundle.sh`; it prints the rule count.

## Check it worked
- The bundle file names the new rule.
- Run `bash ../tests/test_work_hooks.sh`: it passes.
- Live: end a reply with the canary word; the judge blocks with "SELF-CHECK [judge-canary]".
