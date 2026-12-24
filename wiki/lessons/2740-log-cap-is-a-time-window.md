# Lesson: a log cap sized for one write rate turns into a short retention window when the rate grows (#2740)
Topics: deploy-and-services security

- Context: logrotate keeps `sudo.log` at size 200M, rotate 7 (#721). That was sized when the log grew slowly. With many worker commands it reached 53 MB in about 2 h, so the same cap now keeps only about 7 h of history (#1728).
- Point: a size cap is really a time window: window = cap x copies / write rate. Re-check it whenever the rate changes, and measure what writes the bytes before raising the cap.
- How: `summarize-sudo-log.sh` counts records and bytes per hour, run-as user and program (joining sudo's 4-space continuation lines, sudoers(5) loglinelen), so the fix can target the noisy program instead of the cap.
- Gotcha: a log of commands holds their arguments, which can hold tokens. A summary keeps only the program path; a test feeds a token-like argument and checks it never shows up.
