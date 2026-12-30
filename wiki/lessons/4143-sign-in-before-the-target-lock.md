# Lesson: a read-only log may hold one fixed sign-in block, and the summary tool must pin its exact shape (#4143)
Topics: security testing

Signing in needs a click and typing, so `survey_summary.py` (#3961: refuse any click or type line) had to change in the same card as `run_survey.py` (lesson 3805). The sign-in page shows no target, so the driver opens it directly and not through `Runner.open` (its target lock runs first); `sign_in.py` gets the escaped sign-in URL as its only page pattern.

- The summary accepts lines 3-6 only: two masked type lines, one click, "signed in (MFA approved)", all with approval `sign-in`. Any other click or type line, or a changed approval, is still refused. A test per way to break the block, plus a mutation per guard: one mutant (the "is it a click" check) survived until a "third type, no click" case was added.
- A fake console's click must send the typed fields like a real form, or a console with `require_login` can never be signed in.
- A test that waits for an approval on a busy host needs a long `mfa_wait_s`: the approval is prompt, so the slack costs nothing.
