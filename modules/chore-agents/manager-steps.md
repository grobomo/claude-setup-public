# Chore kind: manager steps (#5404)
<!-- Index: Chore kind: manager steps || rules read by tools/chore-kinds/manager-steps -->

Kind 5 of the scheduled chore agents ([plan](../../wiki/plans/scheduled-chore-agents.md), #4734). Waiting "Manager step from PR N" cards run themselves when the step has a scripted form.

No model is used: the gates are plain code, so a card's text can never talk the run into more than the rules below allow.

## What runs
A card step is scripted when its body (comments are ignored) names exactly one command: a path under tools/ or modules/ that is an executable file in the repo, optionally with flags. Nothing else as arguments.

## What never runs ("hand: #N reason")
- The text says sudo, gsu, a secret, token, password or credential, a login, or a deploy tap.
- The text names a protected path (tier S or P, tools/check-protected-paths).
- More than one command, or none.
- More than 3 steps in one run (the rest wait for the next run).

## How a step closes
The command runs through tools/keep-output (output kept as a file). Exit 0: tools/board close-step N --evidence FILE PROOF posts one proof line and moves the card to Verify with no ask. A failing command leaves the card open.

## Run and health
tools/chore-agent manager-steps (every 2 h, at most 12 runs a day). Health line in SESSION FACTS comes from tools/chore-agent --facts. Dry run: `python3 -I tools/chore-kinds/manager-steps --dry-run` lists "would run: #N CMD" and runs nothing.
