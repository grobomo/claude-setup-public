# Plan: log forwarding (rsyslog, mutual TLS)

Status: draft 2026-12-10 (step d of [fleet-deploy](fleet-deploy.md), issue #68).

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
