# Plan: modular VPS builder (secure a new server to our standard)
<!-- Index: Modular VPS builder: secure a new server to our standard || draft, #68 -->

Status: built (CI twice-run check: #1274; its workflow YAML waits for the manager). Accepted 2026-12-08 (engine: [0029](../decisions/0029-ansible-for-vps-builder.md)); question 2 answered (deploy user). Built: 16 roles under `modules/vps-builder/roles/` (updates, admin, deploy, ssh root off, firewall, timezone, journald, auditd, selinux, CIS baseline, logs, claude code, remote workers) and fleet deploy.
Card: claude-comms#68. Test bed: the second VPS ("vps2").

## Goal (user, 2026-12-08)
"secure this new vps to the same standard we did with this one ...
build automation to make the next vps setup as easy and reliable as
possible ... in a modular way so its easy to update individual
components ... a robust and well designed system for building out
vpses, using this one as a test".

## What "our standard" is (from server-changelog.md + lessons)
| Component | This server | vps2 now (2026-12-08 01:15 CST) |
|---|---|---|
| updates | applied, kernel current | 152 pending, 247 security advisories |
| admin user | normal user in wheel | none (root only) |
| SSH | keys only, no root, harden drop-in | root + PASSWORD login on |
| firewall | firewalld, ssh only | inactive |
| SELinux | permissive -> enforcing plan | disabled |
| time zone | America/Chicago | UTC |
| journal | persistent | not persistent |
| auditd | on + 13 rules | on, default rules |
| CIS scan | OpenSCAP baseline + triage | never scanned |
| monitoring | login alerts, digest, heartbeat | none |
OS: vps2 was AlmaLinux 9.8; the user reinstalled it with 10 on 2026-12-08
(01:2x CST), so the stopgap is gone and the survey must be redone. The builder
must handle both (lesson 2).

## Options for the engine
A. **Ansible** (`ansible-core` 2.16, AlmaLinux AppStream = distro
   package): one *role* per component; `--tags ssh` updates one
   component; `--check --diff` is a free read-only dry run; built-in
   idempotency (safe re-runs) and error handling. CIS remediation from
   the distro's own `scap-security-guide` playbooks
   (`/usr/share/scap-security-guide/ansible/*cis_server_l1.yml`), so
   no third-party roles. Our tested safety-net scripts (SSH trial,
   SELinux trial) run inside roles, not rewritten.
B. **Own shell modules + a runner** (like today): no new tool, but we
   re-build idempotency, check mode, templates and remote runs.

Community opinion (Reddit, not docs): most say Ansible pays off even
for 1-2 servers ("documentation of how you set things up"); one
firsthand report says learning it cost more than it saved for 3 nodes.
Threads: r/selfhosted 1qu3b5w, 1dycm16, 1trf6tu.

**Pick: A.** The user asked for modular + robust; roles + tags + check
mode are exactly that, from distro packages only.

## Design (if A)
- `modules/vps-builder/` : `site.yml` (all roles in order),
  `roles/<component>/` each with tasks, defaults, README, a `verify`
  task list; `inventory.example` (placeholders; the real inventory
  lives untracked in ~/.config/claude-setup/).
- Engine parts: `ansible-core` + `rhel-system-roles` (both AppStream):
  our roles hold our settings and call the system roles
  (`redhat.rhel_system_roles.sshd`, `.firewall`, `.selinux`,
  `.journald`, `.auditd`, `.sudo`); built-in modules for the rest.
- Components (roles), in order: `updates`, `admin_user`, `ssh_keys`,
  `ssh_key_only` (wraps enable-ssh-key-only-login.sh trial),
  `firewall`, `timezone`, `journald`, `auditd_rules`, `selinux`
  (wraps set-selinux-mode.sh), `cis_baseline` (SSG playbook + our
  exception list from cis-scan-triage), `monitoring` (later).
- Every role: idempotent; second run reports `changed=0` (tested).
- Proof of "same standard": OpenSCAP CIS scan before and after on
  vps2, compared with this server's result.
- CI: run site.yml against AlmaLinux 9 and 10 containers, twice
  (second run must change nothing).
- Lockout safety: SSH and SELinux changes keep their auto-rollback
  trials; root login is closed only after the admin user's key login
  is proven from a NEW connection (lesson 8, 55).

## Progress
- 2026-12-08 02:16 CST: 6 roles applied to vps2 one by one, verified
  there; full rerun changed=0. Seen once: the auditd config step
  reported a change on the first full run after the reboots, then
  never again (cause unknown; watch on the next server).
- 2026-12-08 03:30 CST: role vps_deploy_user applied + break-it tested
  (wrong from= refused; empty from= refused by the role).
- 2026-12-08 11:59 CST: inventory already on deploy. Role vps_admin_user
  applied (wheel, locked password, this server's 2 keys); rerun
  changed=0; break tests refused. Open: admin sudo on vps2 (asked, #68).
- 2026-12-08 12:04 CST: root login off (role vps_ssh_root_off, 3-min
  auto-rollback trial; rollback break test passed).
- 2026-12-08 14:25 CST: role vps_cis_baseline (oscap --remediate with
  SSG's own fixes, 87 group-A rules; no extra Ansible collections):
  58 fixed, 29 already passing; rerun 0 failing, changed=0. Full CIS
  L1 scan vps2: pass 233, fail 59, n/a 32 (this server's first scan:
  176/116). Held back: sshd idle timeout (phone SSH), journald
  forward_to_syslog (log-forwarding design).
- 2026-12-08 14:27 CST: group B on vps2 (11 rules + crypto policy with
  a 3-min rollback trial): full scan pass 245, fail 47, n/a 32. Held
  back: faillock unlock_time 0, AIDE, sshd idle timeout, journald
  forwarding.
- Next: same role here via gsu (#5, plan ready); CI syntax check;
  then Claude on vps2.

## Phases (each one worker-ok card, in this order)

1. Sixteen roles under `modules/vps-builder/roles/` and fleet deploy (built: #5).
2. Monitoring role: a role that installs the monitoring agent we already use on the first server (see `modules/monitoring/`), with a syntax check and a role test. Vet the software first (rule 6). (built: #1254: role `vps_monitoring` installs the heartbeat sender; login alerts and digest need the private board, so they are not in it. Open: the GitHub-side check watches one heartbeat issue, so a second server's issue is not alarmed yet.)
3. CI twice-run check: a job that applies the playbook twice in a container and fails if the second run reports changes (idempotence). The workflow file itself goes under "## Needs the manager" (worker tokens cannot push workflows). (built: #1274: `modules/vps-builder/check-playbook-idempotent.sh` plus `idempotence-check.yml`, see [howto](../howto/vps-idempotence-ci.md))

Not in this list: applying roles to a real server (deploy-fleet needs one approval and gsu).

## Decided 2026-12-08 (Claude: easy to undo)
- Engine: A, Ansible ([0029](../decisions/0029-ansible-for-vps-builder.md)).
- Admin user: same name as this server, the user's phone + backup keys.
- Stopgap done 01:20 CST: vps2 password login off (server-changelog).

## Decided 2026-12-08 (user, #68): question 2 = a
Deploy user, key only, from this server only, sudo without password.
The user also made Claude responsible for deploying VPS2 and running a
Claude instance there (plan: [multi-claude](multi-claude.md)).

## Was open (answered above)
2. How does the builder get root on vps2 after root login is closed?
   a) (my pick) a `deploy` user, key only, key limited to this
      server's address (`from=`), sudo without password: automation
      works unattended; the risk is that this server's key = root
      there. b) sudo with your password each run (you type it).

## CIS baseline: one role for both servers (2026-12-08, #5)
The first scan here (2026-12-06: pass 176, fail 116, n/a 32) was
triaged (private wiki: plans/cis-scan-triage.md) but its fixes were never applied:
live 2026-12-08: rp_filter=0, accept_redirects=1, ptrace_scope=0,
suid_dumpable=2 (all CIS gaps). Plan: build role cis_baseline from the
triage (group A first), test on vps2, then apply here through gsu;
rescan both and compare with 176/116.
