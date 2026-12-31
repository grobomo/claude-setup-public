# Lesson: CI screenshot artifacts expire in 7 days, so evidence a review must see goes in the wiki as a PNG, cited with its run and commit (#4535)
Topics: comms-app testing

Review of #4048: "I looked at the screenshots" is not evidence. The take-screenshots job already uploads every PNG (`gh run download RUN -n comms-app-screenshots`), but with retention-days 7 the link dies within a week. Copy the needed PNGs to wiki/ux-walks/s/ and embed them in a page, so they show on a phone.

Cite a CI run with its head commit (`gh run view RUN --json headSha,conclusion`), and explain a red run with its log line (`gh run view RUN --log-failed | grep -E 'Error|error'`), not with "a later head replaced it".

Gotcha found this way: Playwright's `wait_for_function("expr")` evals a string, which a `script-src 'self'` CSP blocks; write `"() => expr"`.
