# 0002: log roles passed an empty CA path
<!-- Index: RCA 0002: log roles passed an empty CA path -->

Found: 2026-12-10 CST, by the new CI job log-forwarding-e2e
(first run, ship 38a3980, #68). Never reached a real server.

## Symptom
Both e2e legs failed at "receiver role applies": the
rhel-system-roles logging role said "tls is enabled in
from_senders; you must specify logging_pki_files ca_cert_src
and/or ca_cert".

## Timeline
- Roles written earlier on 2026-12-10; unit test of
  vps_log_cert green.
- First e2e run (38a3980): failed. Fixed in the next ship.

## Cause chain (5 whys)
1. Why did the logging role fail? `logging_pki_files.0.ca_cert`
   was empty.
2. Why empty? It is `{{ vps_log_ca_cert }}`, which was
   undefined at that point (the role's check uses `d("")`, so
   undefined looked empty instead of erroring).
3. Why undefined? `vps_log_ca_cert` (and `_cert`, `_key`) live
   only in vps_log_cert's defaults, and our roles load it with
   `include_role`. Its defaults stay private unless
   `public: true` (source: `ansible-doc include_role`, option
   `public`; reproduced with two dummy roles).
4. Why not seen while writing? I assumed included-role defaults
   behave like `roles:` defaults (they are exposed there).
5. Why could that assumption ship? No test ran receiver/sender
   with the real cert role defaults before the e2e job.

## Why tests missed it
- test_vps_log_cert.sh tests the cert role alone.
- Only the e2e job ran the roles together; it did its job.

## Fix
`public: true` on the vps_log_cert include in both roles.
New fast test `modules/vps-builder/tests/test_log_role_vars.sh`
(no root): real roles, stubbed cert tasks and logging role that
asserts CA/cert/key are non-empty. Without `public: true` both
checks fail (mutation run on a copy).

## Prevention
- Done: the wiring test above runs in CI next to the cert test.
- Done: lesson in wiki/lessons.md.
- Pattern: a role that only gets values from another role via
  `include_role` needs `public: true`, or its own defaults.
