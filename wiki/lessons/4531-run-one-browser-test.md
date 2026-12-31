# Lesson: prove one browser test without Playwright on the host by running it through tools/check-comms-app-browser --run SCRIPT DIR (#4531)
Topics: comms-app testing

The host has no Playwright, so a test such as modules/comms-app/tests/test_approval_safari_link.py prints "browser part ... skipped" and only its static string checks run. That proves the source text, not the behaviour (#4531 review of #4044).

`tools/check-comms-app-browser --run modules/comms-app/tests/test_approval_safari_link.py DIR` runs the same file inside the throwaway browser sandbox against the sample-data app, passing BASE_URL and /out, and copies the screenshots it writes to DIR. In about two minutes it showed the PASS lines for the refused-clipboard and plain-https-button cases, plus two PNGs to look at.

The full check (no --run) does every screenshot and can pass the 10 minute call limit on a busy host. For one feature, prefer --run with that feature's test. The take-screenshots CI job covers the full set.
