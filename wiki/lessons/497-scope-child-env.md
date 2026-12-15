# Lesson: give each child process only the env vars it needs (#497)

`apply-approval-requests.py` started every sub-run with `dict(os.environ, ...)`. The batch job holds the secrets of both kinds, so a sign-log-cert run also got the fleet SSH key, inventory and known_hosts, which sign-log-cert.yml never passes. Inheriting the parent env widens what each child can leak.

- Build the child env from an allowlist per kind: the secrets that kind's own workflow passes, plus a short base (PATH, HOME, locale, TMPDIR, any flag the child reads like GITHUB_ACTIONS).
- Gotcha: test fakes that found their log dir through an env var (here `OUT`) go blind once the env is scoped. Bake the path into the fake instead of adding test-only names to the allowlist.
- Test what the child sees, not the code: a probe first on PATH (a wrapper that logs `env | cut -d= -f1` then execs the real tool) plus a decoy secret (`FLEET_STRAY_SECRET`) that must never arrive.

Check: `sh modules/vps-builder/tests/test_apply_pending_approvals.sh` (test 6e); swapping the allowlist for `dict(os.environ)` makes it fail.
