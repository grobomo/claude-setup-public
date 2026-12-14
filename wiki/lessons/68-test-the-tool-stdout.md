# Lesson: a tool that prints a cert on stdout must not let helper commands print there too (#68)

`sign-log-cert.sh` sends the cert to stdout, to be redirected into a file. The first test run still failed: `openssl req -verify` prints "Certificate request self-signature verify OK" to stdout, so that line sat above `-----BEGIN CERTIFICATE-----` and made a broken file. The fix is `>/dev/null 2>&1` on every helper call. A test that checks "stdout is only the cert" caught it; a happy-path "it signs" test would have passed.

Second gotcha: `grep -E '[A-Za-z0-9+/=]{1,8000}'` hung for minutes (huge repeat counts blow up the regex). Check length with `${#VAR}` and characters with `tr -d`.

Check: run the tool with stdout to a file and assert the file holds only the PEM; time any grep with repeat counts over a few hundred.
