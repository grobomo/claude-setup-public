# vps-builder (work in progress: 6 components built and tested on vps2)

Secures a new server to the claude-setup standard with Ansible, one
role per component. Plan: wiki/plans/vps-builder.md. Decision: 0029.

## First steps

Needs on the control machine (AlmaLinux AppStream packages):
`ansible-core` and `rhel-system-roles`. Target: python3.

```
cd modules/vps-builder
ansible-playbook --version
I=~/.config/claude-setup
mkdir -p $I
F=$I/vps-inventory.yml
cp inventory.example.yml $F
```

Then edit the copy and run the dry run below.

Copy the inventory, then dry run, apply,
or apply one component:

    I=~/.config/claude-setup
    F=$I/vps-inventory.yml
    cp inventory.example.yml $F
    A=ansible-playbook
    $A site.yml --check --diff
    $A site.yml
    $A site.yml --tags firewall

Built and tested on vps2 (AlmaLinux 10.2, 2026-12-08): updates,
timezone, journald, auditd, firewall, selinux (to permissive). A
second full run changes nothing. Next: admin user, ssh keys, key-only login,
CIS baseline.

Optional: `vps_claude_pubkey_file` (private inventory) installs one
key for the claude account, `restrict` + `from=` the builder only
(no pty, no forwarding; man sshd). Tag `claude_key`. Used by the
essence tests (#68).

Optional: `vps_claude_ro_pubkey_file` adds `claude-ro`, a read-only
login for Claude: no password, no sudo (asserted), groups adm and
systemd-journal (read logs), key `restrict` + `from=` the builder.
Tag `claude_ro`. Skipped when the var is empty. Fleet plan (#68):
Claude keeps only this login; admin changes run from CI.
Limit: audit logs (/var/log/audit) stay root-only.

Optional: `vps_remote_workers` (list of names) plus
`vps_worker_ctl_pubkey_file` add remote Claude workers (#319,
decision 0062): worker users (no groups, locked password, home
700, linger, per-user memory slice), the `ctl` account whose
only key runs `worker-ctl` (`restrict,no-pty,from=`), the two
scripts from `modules/remote-workers` root-owned, the allow
list, and one visudo-checked sudoers rule. Tag
`remote_workers`. Skipped when either var is empty. Test:
`tests/test_vps_remote_workers.sh` (CI, alma10 + debian12).

Optional: `vps_heartbeat_repo`, `vps_heartbeat_issue`,
`vps_heartbeat_user` (#1254) install the heartbeat sender of
`modules/monitoring/heartbeat` as a system timer (every 15 min)
running as that existing user: script and timer are the repo's own
bytes, root-owned; settings in `/etc/claude-setup/heartbeat.env`
(no secret). Give each server its OWN heartbeat issue. The role
needs `gh` installed and the user logged in (`gh auth login`, done
by hand: the role never handles a credential). Tag `monitoring`.
Skipped unless all three are set. Tests: `tests/test_vps_monitoring.sh`
(container, syntax check + apply + rerun) and
`tests/test_vps_monitoring_static.sh` (anywhere).

## Tests
`tests/test_vps_firewall_auditd_static.sh` checks roles `vps_firewall` and `vps_auditd` without ansible or root: ssh is allowed and never removed, the audit rule for the admin's `.ssh` folder is only added when the folder exists, the audit log folder has no world bits (#1199).
`tests/test_vps_claude_ro_user.sh` plays the claude-ro role on
the container itself (root, throwaway container only; CI job
`vps-claude-ro-user`, AlmaLinux 10 + Debian 12): account,
groups, locked password, key line, drift repair (wheel,
sudoers file, extra key removed), and refusals.
Local run: `podman run --rm -v "$PWD:/vb:ro,Z" almalinux:10`
then install ansible-core and run the script.

## Fleet deploy from CI (#68, step b)
`.github/workflows/deploy-fleet.yml` runs site.yml from GitHub
Actions, so no admin key needs to live on the Claude server. Manual
start (inputs: tags, limit, apply; default is a dry run). The job
uses the "fleet" environment: a required reviewer approves each run,
admin bypass is off, and only `main` may deploy.
Approve in a mobile browser: the GitHub phone app cannot approve
deployments (seen by the user, #68). All private values are
environment secrets: `FLEET_INVENTORY`, `FLEET_KNOWN_HOSTS`
(pinned; an unknown or changed host key fails the run),
`FLEET_SSH_KEY`, optional `FLEET_CLAUDE_RO_PUB`,
`FLEET_WORKER_CTL_PUB` (remote workers ctl key) and
`FLEET_LOG_CA_CERT` + `FLEET_LOG_CA_KEY` (log CA, both or neither;
written to 0600 files, passed by path). The logic and input
allow-lists are in `run-fleet-deploy.sh`; test:
`sh tests/test_run_fleet_deploy.sh` (fake ansible, no network).

The runner has no SSH config, so each host in `FLEET_INVENTORY`
needs `ansible_host` (an alias like `vps2` does not resolve). CI
logs are public: before ansible starts, the script masks
(`::add-mask::`) every address from the inventory and known_hosts.

## Log forwarding (#68, wiki/plans/log-forwarding.md)
Three roles; rsyslog over TLS (port 6514), set up with the
`rhel_system_roles.logging` role.
- `vps_log_cert`: the host makes its own key; the controller
  signs a cert for `vps_log_name` with the fleet log CA
  (`vps_log_ca_cert_src`, `vps_log_ca_key_src`: controller
  paths; the CA key is a "fleet" environment secret). Renews
  `vps_log_renew_days` before expiry.
- Hosts the deploy cannot reach (e.g. the builder itself): run
  `make-log-request.sh NAME KEY_FILE` on the host, paste its
  one line into the `sign-log-cert` workflow (approval needed),
  and take the cert from the run (log or artifact).
- A host CI cannot ssh to (this server): after the signing run,
  `install-log-sender-local.sh [--check] NAME KEY CERT SERVER
  SERVER_NAME` (as root) puts key + cert in place and runs
  `vps_log_sender` locally with the pre-signed cert.
  Path checks (tests 14-18): the script refuses symlinks, '..' and a
  symlinked parent dir. Mutation: replacing the realpath compare
  with ':' fails tests 17 and 18. Removing only the '-L' test is
  not caught (the realpath compare also refuses a symlink file);
  removing both fails 14 and 15 too.
- `vps_log_receiver`: the log host. Accepts only certs from the
  fleet CA whose name is in `vps_log_permitted_clients`
  (x509/name). Firewall: only `vps_log_sender_addrs` may connect.
  Logs land in /var/log/remote. A daily cron rule deletes received
  `console-runner*` files older than `vps_log_retention_days`
  (default 30 = the smallest `retention_days` of the consent
  profiles; `tests/test_log_receiver_retention.sh` keeps them equal).
- `vps_log_sender`: sends to `vps_log_server` (checks its cert
  name `vps_log_server_name`); a disk queue
  (`vps_log_queue_max`) holds logs while the log host is down.

In site.yml: plays for groups `log_receivers` and
`log_senders`, tag `log_forward` (see inventory.example.yml).

Tests: `tests/test_vps_log_cert.sh` (cert role, local) and
`tests/test_log_forwarding_e2e.sh` (CI job `log-forwarding-e2e`:
four systemd containers; happy path, wrong CA, unlisted name,
plain TCP, outage queue; plus a mutant run with x509/name
turned off, which must fail checks 8 and 9).

Fleet log CA (made 2026-12-10, valid 10 years): the cert is public in
`files/fleet-log-ca.crt` and in secret `FLEET_LOG_CA_CERT`; the key
exists only in secret `FLEET_LOG_CA_KEY` (fleet environment, no local
copy). If the key is lost or leaked: make a new CA, replace both
secrets and the file, and rerun `--tags log_forward` on every host
(hosts re-sign because their cert no longer matches the CA).

## Layout: what each part is and how to run it
Run all from `modules/vps-builder`. Playbooks: `ansible-playbook NAME`.
- `site.yml`: the main playbook, all roles (see the top).
- `idempotence-check.yml`: the container-safe roles; run it through `check-playbook-idempotent.sh`.
- `log-sender-local.yml`: make this host a log sender; run it through `install-log-sender-local.sh`.
- `inventory.example.yml`: copy it to the private inventory and edit.
- `inventory.local.example.yml`: the same for Claude on the VPS itself (localhost, no deploy account); see the guide, part 5.
- `ansible.cfg`: Ansible settings for this directory (read automatically).
- `group_vars/`: `all.yml` holds the defaults for every server; override per host in the inventory.
- `files/`: `fleet-log-ca.crt`, the public fleet log CA cert.
- `tests/`: one script per role or script, run as `bash tests/NAME.sh` from this directory (CI runs them).
- `check-playbook-idempotent.sh`: run a playbook twice, fail if the second run changes anything.
- `check-customer-inventory` `INVENTORY`: refuse a customer inventory that has fleet-only settings (remote workers, ro/ctl pubkeys, heartbeat repo, log sender/receiver groups) or a host that leaves the deploy key to the role default (each host must set `vps_deploy_pubkey`, or a `vps_deploy_pubkey_file` other than the default), or that sets `vps_admin_user` without its own `vps_admin_keys_file` (#3890); key file paths are compared after `~` expansion and normalising, so `a/./b` matches `a/b` (#3902); step 13 of the assisted console run runs it first (#3788).
- `check-quickstart-pin` `[--bump | --ci] [TARGET]`: lists the set-up guide and builder files (`wiki/howto/set-up-new-vps.md`, `modules/vps-builder/`, `modules/hardening/`) that differ between the commit pinned in quickstart step 10 (the V and W boxes) and TARGET (default `origin/main`): one path per line with exit 1, or the pin with exit 0. `--bump` refuses a TARGET that is not on `origin/main` or whose guide has no part 5 heading, then rewrites only the V and W boxes; without it nothing is written. `--bump` also refuses (exit 2) when the newest commit at or before TARGET that changed one of those files has no CI run, or a run that did not end in success; `--ci` checks only that and writes nothing (#4473). Check `gh pr list --search customer-quickstart.md` before a bump (#4307).
- `run-fleet-deploy.sh`: CI entry for the fleet deploy.
- `make-log-request.sh`: run on a host to make a log cert request.
- `sign-log-cert.sh`: sign a log cert request with the fleet CA.
- `fetch-received-log.sh` `TARGET REMOTE_FILE OUT`: copy the console-runner lines of the received syslog (a file under /var/log/remote/ on the log host) to a new 0600 file (a line is kept only when its syslog tag is `console-runner:` or `console-runner[PID]:`, not when the text merely contains it, #3921) (OUT must not resolve inside the repo tree, symlinks included: exit 2, #3883), for `log_sender.py check --received OUT` (#3709).
- `install-log-sender-local.sh`: put a pre-signed cert in place on this host (root).
- `validate-approval-requests.py`: check queued deploy requests before approval.
- `apply-approval-requests.py`: apply the queued deploy requests in one gated job. Writes a master-log line per request (vps-builder.applied / vps-builder.failed, #2980).

### Roles
- `roles/`: one directory per component, listed below.

Run one with `ansible-playbook site.yml --tags TAG`.
- `vps_updates`: all package updates, reboot only if needed.
- `vps_timezone`: set the time zone.
- `vps_journald`: persistent journal.
- `vps_auditd`: audit watch rules.
- `vps_firewall`: firewall on, ssh allowed.
- `vps_selinux`: set the SELinux mode.
- `vps_admin_user`: the admin account.
- `vps_deploy_user`: the deploy account, key limited to the builder.
- `vps_ssh_root_off`: close root ssh login.
- `vps_cis_baseline`: OpenSCAP and the CIS baseline scan tools.
- `vps_claude_code`: install Claude Code from the signed repo.
- `vps_ssh_key_only`: ssh password login off (the tested script, with a trial).
- `vps_claude_ro_user`: read-only `claude-ro` login.
- `vps_remote_workers`: remote worker users and the `ctl` account.
- `vps_monitoring`: heartbeat timer.
- `vps_log_cert`: host log key and signed cert.
- `vps_log_receiver`: the log host.
- `vps_log_sender`: send logs over TLS.

### Undo, one role at a time
One line per role (#4386). Each command line is at most 38 columns and a command with `sudo` is a **[customer box]**: paste it yourself. Only the customer account (the admin) runs them; Claude never does. A role never removes packages it only updated, so those lines say what to do instead.
- `vps_updates`: Undo: no safe undo, updates are not rolled back. To see them: `sudo dnf history`. Last resort: rebuild from the provider's image.
- `vps_timezone`: Undo: set the old zone back **[customer box]**:

      sudo timedatectl set-timezone Z

- `vps_journald`: Undo: the system role owns the files; list them, remove by hand what is marked Ansible managed, then restart **[customer box]**:

      D=/etc/systemd/journald.conf.d
      sudo grep -rl \
        'Ansible managed' $D
      sudo systemctl restart \
        systemd-journald

- `vps_auditd`: Undo: the system role owns the rules file; list it, remove by hand, reload; auditd stays **[customer box]**:

      D=/etc/audit/rules.d
      sudo grep -rl \
        'Ansible managed' $D
      sudo augenrules --load

- `vps_firewall`: Undo: open nothing new; put back the removed services you need **[customer box]**:

      sudo firewall-cmd --permanent \
        --add-service=cockpit
      sudo firewall-cmd --reload

- `vps_selinux`: Undo: no safe undo, a relabel is not reversed. Keep permissive. The role ran the script from the repo and did not install it, so run it from `modules/hardening/selinux` **[customer box]**:

      sudo sh set-selinux-mode.sh undo

- `vps_admin_user`: Undo: remove the admin account only from another admin login **[customer box]**:

      sudo userdel -r ADMIN

- `vps_deploy_user`: Undo: remove the deploy account and its sudo rule **[customer box]**:

      D=/etc/sudoers.d
      sudo rm -f $D/90-dep*
      sudo userdel -r deploy

- `vps_ssh_root_off`: Undo: root ssh login back on (not advised) **[customer box]**:

      F=/etc/ssh/sshd_config.d
      sudo rm $F/01-claude-root*
      sudo systemctl reload sshd

- `vps_cis_baseline`: Undo: no safe undo for the fixes it made; the scan tools can go **[customer box]**:

      sudo dnf remove \
        openscap-scanner \
        scap-security-guide

- `vps_claude_code`: Undo: remove the package, the repo and the claude account **[customer box]**:

      sudo dnf remove claude-code
      R=/etc/yum.repos.d/claude*.repo
      sudo rm -f $R
      sudo userdel -r claude

- `vps_ssh_key_only`: Undo: password login back on **[customer box]**:

      D=/usr/local/sbin
      S=enable-ssh-key-only-login.sh
      sudo sh $D/$S undo

- `vps_claude_ro_user`: Undo: remove the read-only account **[customer box]**:

      sudo userdel -r claude-ro

- `vps_remote_workers`: Undo: for each worker NAME and the `ctl` account **[customer box]**:

      sudo userdel -r NAME
      sudo userdel -r ctl
      D=/etc/sudoers.d
      sudo rm -f $D/worker-ctl
      A=/etc/claude-setup
      sudo rm -f $A/*.allow

- `vps_monitoring`: Undo: stop the heartbeat timer and remove its files **[customer box]**:

      T=send-heartbeat.timer
      sudo systemctl disable --now $T
      D=/etc/systemd/system
      sudo rm -f $D/send-heartbeat.*
      sudo rm -rf /etc/claude-setup
      sudo systemctl daemon-reload

- `vps_log_cert`: Undo: remove the host log key and cert **[customer box]**:

      P=/etc/pki/tls
      sudo rm -f $P/certs/fleet-log*
      sudo rm -f $P/private/fleet-log*

- `vps_log_receiver`: Undo: stop receiving logs and drop the daily prune **[customer box]**:

      D=/etc/cron.d
      sudo rm -f $D/vps-log-ret*
      sudo firewall-cmd --permanent \
        --remove-port=6514/tcp
      sudo firewall-cmd --reload

- `vps_log_sender`: Undo: the system role owns its rsyslog files; list them, remove by hand what is marked Ansible managed, then restart **[customer box]**:

      D=/etc/rsyslog.d
      sudo grep -rl \
        'Ansible managed' $D
      sudo systemctl restart rsyslog
