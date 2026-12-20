# Deploy to many VPSes safely
<!-- Index: Deploy to many VPSes safely || approve-gated workflow, canary then batches (#68) -->

How a change reaches every VPS: Claude writes it, you tap Approve, a fixed workflow runs it. Design: [fleet-deploy](../plans/fleet-deploy.md). Key decision: [0037](../decisions/0037-fleet-key-in-ci-any-source.md). Tested on: AlmaLinux 10 (vps2, 2026-12).

## The rules
- No admin key on the Claude server. It lives only in the GitHub environment `fleet` (a secret nobody can read back).
- Every run needs your tap on "Approve" (required reviewer, admin bypass off). Claude cannot approve.
- Hostnames, IPs and pinned host keys are secrets too, never in the repo.
- Default is a dry run (`--check`): it shows what would change and changes nothing.
- A changed host key fails the run (no `StrictHostKeyChecking=no`).

## Parts
- Workflow: `.github/workflows/deploy-fleet.yml`
- Logic and input checks: `modules/vps-builder/run-fleet-deploy.sh`
- Playbook and roles: `modules/vps-builder/site.yml`
- Tests: `modules/vps-builder/tests/test_run_fleet_deploy.sh`

## Secrets in the `fleet` environment
Required:
- `FLEET_INVENTORY`: inventory YAML (shape: `inventory.example.yml`)
- `FLEET_KNOWN_HOSTS`: pinned host keys
- `FLEET_SSH_KEY`: admin private key

Optional: `FLEET_CLAUDE_RO_PUB`, `FLEET_WORKER_CTL_PUB`, `FLEET_LOG_CA_CERT` and `FLEET_LOG_CA_KEY` (both or neither).

## Make a change (every time)
1. Claude edits a role, tests it in CI containers, and opens a PR. You merge it (the workflow only runs from `main`).
2. Claude starts `deploy-fleet` with the role tag (e.g. `claude_ro`), a dry run, and `limit` set to the canary host.
3. You get an approval request in GitHub. Tap Approve.
4. Read the dry-run log: "changed" tasks are what would happen.
5. Start it again with `apply` on, same canary. Approve.
6. Claude checks the canary with its read-only login `claude-ro` (no sudo; journal and adm groups).
7. Run again with `limit` set to the next batch (a comma list of hosts, e.g. 10% of the fleet), check, then the rest. Leave `limit` empty only for the last batch.

Not built yet: Ansible's own `serial: [1, "10%", "100%"]` and `max_fail_percentage: 0` (design point 7 of the plan). Today the batches are your `limit` choices; a failed host stops that run's play for it, so keep batches small.

Proof of each run: the workflow log plus the merged git commit.

## Add a VPS
1. Build it as in [set-up-new-vps](set-up-new-vps.md).
2. Read its host key from the provider console, and compare with `ssh-keyscan`.
3. Add the host to `FLEET_INVENTORY` and its key to `FLEET_KNOWN_HOSTS` (Settings, Environments, fleet, Secrets: edit the whole value).
4. Run `deploy-fleet` as a dry run limited to the new host.

## Logs
Each VPS sends logs over TLS (port 6514, client certificate) to the log host, so a wiped VPS leaves a copy. Private keys are made on each host and never leave it; only requests (CSRs) move. The CA key is in the `fleet` environment, so signing needs your tap too. See [log-forwarding](../plans/log-forwarding.md).

## If something goes wrong
- "host key verification failed": the VPS key changed. Do not bypass it. Compare with the provider console, then fix `FLEET_KNOWN_HOSTS`.
- "X is empty": a secret is missing in the `fleet` environment.
- Run stuck waiting: unapproved runs fail after 30 days (GitHub docs).
- Lost access to the admin key: re-run the `vps_deploy_user` role with a new key (undo path in decision 0037).

## Limits (honest)
- The admin key works from any address (GitHub runners share IP ranges, so `from=` is not usable). A leaked secret is not IP-limited.
- Required reviewers work only in public repos on the free plan, so the workflow is public and everything private is a secret.
