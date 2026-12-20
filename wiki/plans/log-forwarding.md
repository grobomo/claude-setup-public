# Plan: log forwarding (rsyslog, mutual TLS)
<!-- Index: Log forwarding, rsyslog mutual TLS (#68) -->

Status: building: roles, CI e2e test and sign-log-cert workflow built (#68, 2026-12-14); this-server-as-sender steps 2-5 (run the request, VPS2 receiver deploy, install cert + rsyslog here, marker test) left. Step d of [fleet-deploy](fleet-deploy.md).

## Goal
Each VPS sends its logs to a log host. If a VPS is wiped or its
logs are deleted, a copy survives. Practice: VPS2 receives.

## Sources
- RHEL 10, Risk reduction and recovery operations, ch. 5
  "Configuring a remote logging solution", 5.5 TLS:
  https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/html/risk_reduction_and_recovery_operations/configuring-a-remote-logging-solution
- Same guide, "Using the logging RHEL system role with TLS".
- Role docs on disk: /usr/share/ansible/roles/rhel-system-roles.logging/README.md
  (`tls`, `pki_authmode`, `permitted_clients`, `permitted_server`,
  `cert`/`private_key` = paths already on the host).
- Community (rule 7): Reddit had no useful threads (checked for #68).
  Prior art = the official `logging` role itself; no new software.

## Design
1. Roles `vps_log_receiver` / `vps_log_sender` wrap
   `redhat.rhel_system_roles.logging` (same pattern as vps_journald,
   vps_firewall). rhel-system-roles is already vetted (decision 0029).
2. Transport: TCP 6514, TLS, `pki_authmode: x509/name`. The receiver
   accepts only names in `permitted_clients`; the sender talks only
   to `permitted_server`. Plain tcp/udp inputs: none.
3. Private CA for logs only ("fleet log CA"):
   - CA key: GitHub "fleet" environment secret (approval needed per
     run, like the admin key). CA cert: public, in the repo.
   - Each host makes its own key + CSR (openssl, key 0600, never
     leaves the host). The deploy job fetches the CSR, signs it
     with the CA key in the job, puts the cert back.
   - Certs: 1 year; rerun signs again 30 days before expiry.
4. Receiver: firewalld opens 6514 only for sender addresses
   (inventory, never in the repo). Logs land in
   /var/log/remote/<host>/ (role default layout), logrotate.
5. Sender: disk-assisted queue, so logs buffer when the
   receiver is down and are sent later.
6. Receiving needs no shell account (no ssh key for logs).

## Tests (containers in CI, then VPS2)
Script: `modules/vps-builder/tests/test_log_forwarding_e2e.sh`
(CI job log-forwarding-e2e; a mutant run with anon auth must
fail the two refusal checks).
- Happy: sender message appears on the receiver.
- Break: cert from another CA is refused.
- Break: right CA, name not permitted is refused.
- Break: plain TCP (no TLS) to 6514 is refused.
- Outage: stop receiver, log, start it, message arrives.
- Rerun changes nothing (idempotent).

## Rollout
1. Roles + container tests (no change to any server).
2. Ask the user: CA key into GitHub (security boundary).
   Done 2026-12-10 (user "yes" on #68): secrets FLEET_LOG_CA_KEY
   and FLEET_LOG_CA_CERT; cert also in files/fleet-log-ca.crt.
3. Dry run, then real run on VPS2 as receiver (user approves).
4. Senders: VPS2 itself as a smoke test, then this server
   (needs a sudo window; logged in the changelog).

## Open
- Which host is the log host long term? VPS2 for practice.
  With 100 VPSes: a dedicated small log host (2 for safety).
- Why it helps: a sender can only add lines; it cannot
  delete what the receiver already stored.

## This server as a sender (card #68, plan agreed 2026-12)
Sender with no ssh to it from CI: this server cannot be a
deploy target, so its key and CA signing are split.
1. DONE (this change): `make-log-request.sh NAME KEY` on the
   host makes the key (0600, stays) and prints a one-line
   request. Workflow `sign-log-cert` (`.github/workflows/sign-log-cert.yml`, installed by the manager; needs the "fleet"
   approval) runs `sign-log-cert.sh`: checks the request,
   signs with the CA key (never leaves the job), prints the
   cert (public) and keeps it 7 days as an artifact. Same
   cert fields as role vps_log_cert. Tests:
   `tests/test_sign_log_cert.sh` (CI wiring: see the .draft file).
2. Next (sudo window, plan first): run the request script,
   start the signing run, download the cert.
3. Next: add this server to the fleet inventory secret;
   deploy VPS2 as receiver with this server in its
   `permitted_clients` (user approves).
4. Install cert + rsyslog TLS forwarding here: the sender role
   takes a pre-signed cert (built: #1112) and
   `install-log-sender-local.sh [--check] NAME KEY CERT SERVER
   SERVER_NAME` runs `log-sender-local.yml` on this host (built:
   #68 phase 4). Run it as a gsu run, `--check` first.
5. Test: a marked log line appears on VPS2.
Public repo: the cert, host name and request are public in
the run log. Use a name you accept to publish.

## Phases (each one worker card, in build order; "built: #N" marks a built step)

1. Roles `vps_log_receiver` and `vps_log_sender`, the container end-to-end test and its refusal checks (built: #68).
2. `make-log-request.sh` and `sign-log-cert.sh` with the sign-log-cert workflow and tests (built: #68).
3. The sender role accepts a pre-signed cert: a role variable (cert path already on the host) skips the signing in `vps_log_cert`. Tests in `modules/vps-builder/tests/` for both paths (signing as before, pre-signed used as given, key and cert mismatch refused). Mutant: ignore the variable (built: #1112).
4. `install-log-sender-local.sh` and `log-sender-local.yml`: install the key, the pre-signed cert and the sender role on this host (local ansible, no ssh), with input checks and tests (built: #68).

Not in the list (need gsu, a deploy tap or the user): running the request script here, the "fleet" approval for the signing run, the VPS2 receiver deploy, installing the cert and rsyslog on this server, and the marker test.
