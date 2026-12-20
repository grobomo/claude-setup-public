# 0037: fleet admin key lives in CI, without from=
<!-- Index: 0037: fleet admin key in CI, no from= -->

Status: accepted 2026-12-10 CST (user said "yes, do step c" on
#68). Undo: re-run the vps_deploy_user role with a from= key.

## Context
The fleet admin key (ssh as `deploy`, full sudo on each VPS) sat
on the Claude server, locked by `from=` to that server's IP. If
Claude or the server went bad, it could change every VPS. Plan
step c (wiki/plans/fleet-deploy.md): the key moves to the GitHub
environment `fleet` (required reviewer, admin bypass off), and
only the deploy-fleet workflow uses it.

GitHub-hosted runners share wide IP ranges; GitHub advises
not to allowlist them ("permits network access from unrelated
workloads")
(source: https://docs.github.com/en/actions/reference/runners/github-hosted-runners
"IP addresses"), so a useful `from=` is not possible.

## Options
1. Keep the key on the server with from= (status quo).
2. Key in CI, no from= (chosen).
3. Self-hosted runner with a fixed IP: from= stays, but the runner
   is one more server to keep safe.

## Choice and why
Option 2. The server no longer holds any key that can change a
VPS. Each use needs the user's tap on "Approve". Risk left: the
key works from any address; a leaked secret is not IP-limited.
Mitigations: the secret is write-only (GitHub never shows it),
the private half was shredded locally, and the key is limited to
no-agent/no-port/no-X11 forwarding.

## How
Role `vps_deploy_user`: `vps_deploy_pubkey` (key as a string)
and `vps_deploy_key_any_source: true`. Tests:
modules/vps-builder/tests/test_vps_deploy_user.sh (6, 6b).
