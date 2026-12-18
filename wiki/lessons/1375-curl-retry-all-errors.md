# Lesson: curl --retry alone does not retry an HTTP 403; add --retry-all-errors (#1375)

- What happened: two CI workflows failed in the same second when GitHub's release download answered 403 (#1375). One `curl -fsSL`, no retry, failed the whole PR.
- Why: `--retry` only retries errors curl calls transient (timeouts, 408, 429, 5xx). A 403 is final to curl unless `--retry-all-errors` (curl 7.71+) is given. Source: curl man page, options --retry and --retry-all-errors.
- Check: tests/test_install_shellcheck.sh I5 runs a local server that answers 403 twice, then serves; the install must reach the checksum step after 3 requests.
- Gotcha: retry-all-errors also retries real 404s; keep the count small (4) so a wrong URL still fails within ~20 s.

Topics: testing shell-and-scripts
