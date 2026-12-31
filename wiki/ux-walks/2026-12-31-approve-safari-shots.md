# Approve in the iOS home-screen app: screenshots and CI evidence (#4535, part of #4531)
<!-- Index: Approve in Safari screenshots and CI evidence, 2026-12-31 (#4535) || for #4502 / #4044 -->

Follow-up to the review of the #4531 evidence PR (#4048): it said the screenshots were described but not shown, and that the CI links did not name their commit. This page shows both.

## Screenshots

Source: the `comms-app-screenshots` artifact of take-screenshots run 52935823251 (commit 146fea7, the merged head of #4044). The CI job already uploads every PNG the browser tests write (`actions/upload-artifact` step in .github/workflows/take-screenshots.yml), but artifacts expire after 7 days, so the two files are kept here. Fake data only (fake-gh.py).

Home-screen app (`navigator.standalone`): "Open in Safari: deploy 1", then "Copy link" after a tap shows "copied", and the help line names GitHub Mobile.

![standalone](s/4502-approve-standalone.png)

Normal browser: the plain "Approve: deploy 1" button, no link.

![browser](s/4502-approve-browser.png)

## CI runs, with their commit

- test-modules, success, head 146fea7: https://github.com/grobomo/claude-setup-public/actions/runs/52935813394
- take-screenshots, success, head 146fea7: https://github.com/grobomo/claude-setup-public/actions/runs/52935823251

Check: `gh run view RUN --json headSha,conclusion`.

## Why the earlier head b0ed6f7 was red

take-screenshots run 52933043911 (head b0ed6f7) failed in test_approval_safari_link.py. Log excerpt:

```
playwright._impl._errors.Error:
 Page.wait_for_function: EvalError:
 Evaluating a string as JavaScript
 violates the following Content
 Security Policy directive because
 'unsafe-eval' is not an allowed
 source of script: script-src 'self'
##[error]Process completed with exit
 code 1.
```

Cause: the test passed `wait_for_function` a bare expression string. Playwright evaluates such a string with eval, which the app's CSP (`script-src 'self'`) blocks. Head 146fea7 changed only that file, 2 lines: each expression became an arrow function (`"() => ..."`), which Playwright runs as a function without eval. That run is green (above).
