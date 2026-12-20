# Plan: second-family plan reviewer (#259)
<!-- Index: Second-family plan reviewer (#259) || research done, waits on user -->

Status: waiting on user: #259 (paid second-vendor account or key, which vendor, OK to vet the CLI). Research done; tools/review-plan-second-family not built.

## Goal

Plans get one extra review from a non-Claude model, to catch what a same-family reviewer waves through (#207).

## Design (small)

One script, `tools/review-plan-second-family PLAN.md`:

1. Refuse if the file is not under `wiki/plans/` (never send anything else).
2. Scan the text with the existing PII/secret scan; abort on a hit.
3. Send it with a fixed prompt ("find gaps, wrong assumptions, missing phases; list MUST/SHOULD") to the configured vendor CLI in read-only mode, with a timeout.
4. Print the findings. The author folds them in like the subagent review. Exit non-zero if the vendor is not configured, so the step is skippable but loud.

Vendor, key and model live in an untracked config file, never in the repo. One pass per plan (loops burn limits).

## Why this shape

- Same fold-in flow as the fresh-subagent review, so no process change.
- The sanitize gate keeps the privacy risk to "a plan we would publish anyway".
- Config outside the repo keeps it shareable (rule 8).

## Tests (when built)

- Fake vendor CLI on PATH: findings are printed; a plan outside `wiki/plans/` is refused; a plan with a fake token is refused before the CLI runs; a timeout exits non-zero.
- Mutation: remove the scan call; the token test must fail.

## Blocked on the user

1. OK to open a paid account or API key at a second vendor (cost, a secret)?
2. Which vendor: OpenAI (Codex CLI) or Google (paid Gemini)? Never the Gemini free tier.
3. OK to run rule 6 vetting on the chosen CLI?
