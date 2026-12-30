# Quickstart step 10 practice run in an AlmaLinux 10 systemd container (#4222)
<!-- Index: Quickstart step 10 practice run (#4222) || every VPS-side box of quickstart steps 7-10, part 5 of set-up-new-vps and the Uninstall, run in a systemd container; 19 stops and a before/after diff; part of #1199 -->

Run 2026-12-30 in rootless podman, image `quay.io/almalinuxorg/10-init:latest`, started privileged with the host cgroup (as in `modules/vps-builder/tests/test_log_forwarding_e2e.sh`), sshd on, a throwaway key standing in for the phone. I played the customer and the customer's Claude. No guide text was changed. Kept outputs are files in the worker state dir `kept-output/` (tools/keep-output); the table names them.

Pin used for `V` and `W` (newest main when the run began): `422baf790894ab8156188897852490066280896f` (`V` = first 20 characters, `W` = last 20). `OWNER` = the owner of the public repo (not written here).

## Result

- Quickstart steps 7, 8, 9 and the VPS-side boxes of step 10 run. One small stop: step 9 needs a new login (stop 1). `less` needs a terminal and was piped to `head`.
- The `claude` box of step 10 was NOT run (it needs a Claude login). In its place I followed part 5 of `set-up-new-vps.md` by hand (5a to 5d, the 5b edit word for word). Part 5 does NOT run to the end as written: it stopped 15 times (stops 2 to 15, counting 9b). 9 of those are container-only (marked), 6 are not.
- The Uninstall runs, but its login lead-in fails after hardening (stop 16), its Check fails (stop 17) and its key-removal box fails (stop 18). 19 stops in all: 9 container-only, 10 not.
- The user pass on VPS A is still needed to confirm which "container-only" stops a real VPS shares. Test: run the same rows on VPS A.

How the run was driven: each box went through `tools/keep-output podman exec ... rb.sh 'BOX'`, where `rb.sh` keeps shell variables between boxes (like one terminal). "As root" rows ran as root; rows "as cust" ran as a normal login in `wheel` (see Fix 4). `less` has no terminal here, so it was piped to `head`. The phone-side Uninstall boxes ran in the container with a throwaway HOME. Host `127.0.0.1` stood for the VPS address.

## One row per box

Exit code is the box's own. A stop is a row that did not do what the guide says; the Fix lines below name the smallest change that let the run go on.

| Box | Exit | Kept output | Note |
|---|---|---|---|
| step 7 box 1: `ssh -i KEY root@localhost` (client run inside the container) | 0 | `20261230-010322-B1KwSy.txt` | ok |
| step 7 box 2: `grep PRETTY_NAME /etc/os-release` over ssh | 0 | `20261230-010323-uyImjj.txt` | ok, AlmaLinux 10 |
| step 8 box 1: `U=https://claude.ai/install.sh` | 0 | `20261230-010324-Eck6WJ.txt` | ok |
| step 8 box 2: `curl -fsSL $U -o i.sh` | 0 | `20261230-010325-89z7Ph.txt` | ok |
| step 8 box 3: `less i.sh` (no terminal here: piped to `head -3`) | 0 | `20261230-010326-faDAJA.txt` | ok; container-only (no tty) |
| step 8 box 4: `bash i.sh` | 0 | `20261230-010327-VveonX.txt` | ok; prints a PATH warning for ~/.local/bin |
| step 9: `claude --version` in the same shell | 127 | `20261230-010348-L7ZXUg.txt` | STOP 1: command not found (127), PATH not yet updated |
| step 9 after a new step 7 login, as the guide says | 0 | `20261230-010356-PSmNKa.txt` | ok, prints 2.1.358 (Claude Code) |
| `command -v claude` in the new login | 0 | `20261230-010358-cReJFL.txt` | ok |
| step 10 box 1: `A=...` | 0 | `20261230-010405-wTL425.txt` | ok |
| step 10 box 2: `B=OWNER/claude-setup-public`, OWNER = owner of the public repo | 0 | `20261230-010406-oWZsNP.txt` | ok |
| step 10 box 3: `V=` first 20 chars of the sha | 0 | `20261230-010407-3Zz1aV.txt` | ok |
| step 10 box 4: `W=` last 20 chars of the sha | 0 | `20261230-010407-ew6Jle.txt` | ok |
| step 10 box 5: `P="V=$V$W B=$B"` | 0 | `20261230-010408-cNxx0J.txt` | ok |
| step 10 box 6: `G=$A/$B/$V$W` | 0 | `20261230-010409-HmqAvB.txt` | ok |
| step 10 box 7: `H=$G/wiki/howto/set-up-new-vps.md` | 0 | `20261230-010410-JkEr2R.txt` | ok |
| step 10 box 8: `curl -fsSL $H -o ~/set-up-new-vps.md` | 0 | `20261230-010410-XJG2rF.txt` | ok, guide at the pinned sha downloads |
| step 10 box 9: `less ~/set-up-new-vps.md` (piped to `head -2`) | 0 | `20261230-010411-1PvPzH.txt` | ok; container-only (no tty) |
| step 10 box 10: `claude "follow ..."`: NOT run (needs a Claude login). Stand-in: print `$P` and test the guide file | 0 | `20261230-010412-IZ0vEI.txt` | stand-in only; replaced by part 5 below |
| part 5a, as root: `V=.. A=.. B=.. mkdir/cd/curl/tar` | 0 | `20261230-010418-1qg8CX.txt` | ok |
| 5a Check: `ls ~/vb` | 0 | `20261230-010423-z15eT0.txt` | ok |
| part 5b as root: `sudo dnf -y install ansible-core` | 127 | `20261230-010424-4hY5r0.txt` | STOP 2: sudo: command not found (127) |
| Fix 2: `dnf -y install sudo` | 0 | `20261230-010431-6BfXOR.txt` | container-only |
| part 5b as root: `sudo dnf -y install ansible-core` | 0 | `20261230-010436-1nOIVk.txt` | ok |
| part 5b: I, F, mkdir, cd, cp inventory.local.example.yml | 0 | `20261230-010445-vxYAGv.txt` | ok |
| part 5b edit: replace USER (twice) with my own login = root | 0 | `20261230-010446-K2NmYJ.txt` | ok (the edit itself); it leads to STOP 4 |
| 5b Check: `ansible --version` | 0 | `20261230-010447-DH4QON.txt` | ok |
| part 5c as root: `ansible-playbook site.yml --skip-tags deploy_user --check --diff` | 2 | `20261230-010454-oLXKuT.txt` | STOP 3: reboot task fails (local connection), because dnf-plugins-core is absent in check mode |
| Fix 3: `dnf -y install dnf-plugins-core` | 0 | `20261230-010527-8gRuvA.txt` | see Fix 3 |
| part 5c as root again | 2 | `20261230-010530-dE0OAA.txt` | STOP 4: assert vps_admin_user not root (guide: "not root") |
| Fix 4: `useradd -m -G wheel cust`, sudoers drop-in; redo 5a to 5c as cust | 0 | `20261230-010604-AUvTCm.txt` | see Fix 4 |
| part 5a as cust | 0 | `20261230-010616-UvsbQX.txt` | ok |
| 5a Check as cust | 0 | `20261230-010621-lTwtxM.txt` | ok |
| part 5b as cust: `sudo dnf -y install ansible-core` | 0 | `20261230-010622-bXC0ep.txt` | ok |
| part 5b setup as cust | 0 | `20261230-010624-lUSa9T.txt` | ok |
| part 5b edit as cust: USER -> cust | 0 | `20261230-010625-49vM6o.txt` | ok |
| 5b Check as cust | 0 | `20261230-010625-ly1bYk.txt` | ok |
| part 5c as cust | 2 | `20261230-010627-pRQTIr.txt` | STOP 5: ~/.ssh/authorized_keys not found (admin-user role) |
| Fix 5: `install -m600 KEY ~cust/.ssh/authorized_keys` | 0 | (not kept: set-up step) | container-only; not kept |
| part 5c as cust again | 2 | `20261230-010643-ZHD95u.txt` | STOP 6: service claude-ssh-rootoff-rollback.timer not found (check mode) |
| part 5c with `--skip-tags deploy_user,ssh_root_off` | 2 | `20261230-010712-4FhubM.txt` | STOP 7: role redhat.rhel_system_roles.journald not found |
| Fix 7: `dnf -y install rhel-system-roles` | 0 | `20261230-010733-vVjKLD.txt` | see Fix 7 |
| part 5c, same skips | 2 | `20261230-010740-L0ml0y.txt` | STOP 8: auditd role: no attribute audit (package audit absent in check mode) |
| Fix 8: `dnf -y install audit` | 0 | `20261230-010825-7Wl6Uq.txt` | container-only |
| part 5c, same skips | 2 | `20261230-010836-JJU5mh.txt` | STOP 9: service firewalld not found (check mode) |
| Fix 9a: `dnf -y install firewalld` | 0 | `20261230-010932-svepyT.txt` | container-only |
| part 5c, same skips | 2 | `20261230-010936-jxfYeR.txt` | STOP 9b: `firewall-cmd --state` fails, firewalld not running |
| Fix 9b: `systemctl enable --now firewalld` | 0 | `20261230-011133-pD3msY.txt` | container-only |
| part 5c, same skips | 2 | `20261230-011135-tsok1o.txt` | STOP 10: getenforce not found |
| Fix 10: `dnf -y install libselinux-utils policycoreutils` | 0 | `20261230-011238-cBRCod.txt` | container-only |
| part 5c, same skips | 2 | `20261230-011241-bvx9xF.txt` | STOP 11: No package claude-code available (check mode: repo not yet added) |
| part 5c with `--skip-tags deploy_user,ssh_root_off,claude_code` | 0 | `20261230-011348-nP02By.txt` | ok, `failed=0` (changed=11) |
| part 5d as cust: `ansible-playbook site.yml --skip-tags deploy_user` | 2 | `20261230-011457-pUy8aA.txt` | STOP 12: reboot task fails (local connection) after a full update |
| part 5d with `--skip-tags deploy_user,updates` | 2 | `20261230-011525-UF2H5l.txt` | STOP 13: auditd.service fails to start (container-only) |
| part 5d with `...,updates,auditd` | 2 | `20261230-011631-jlPGv1.txt` | STOP 14: /etc/selinux/config missing (container-only) |
| part 5d with `...,updates,auditd,selinux` | 2 | `20261230-011740-X5zg3a.txt` | STOP 15: `loginctl enable-linger claude` fails, no logind (container-only) |
| Fix 15: create /var/lib/systemd/linger/claude (the task`s `creates` file) | 0 | `20261230-011846-bhgEK3.txt` | container-only |
| part 5d with `...,updates,auditd,selinux` | 0 | `20261230-011847-yLnNbH.txt` | ok, `failed=0` |
| 5d Check: 5c again with the same skips | 0 | `20261230-011939-dWOkN5.txt` | ok, `changed=0` |
| Uninstall lead-in: step 7 login as root (as S says) after step 10 | 255 | `20261230-012028-FKYOeN.txt` | STOP 16: Permission denied, root login is off |
| Uninstall lead-in: step 7 login as cust | 0 | `20261230-012029-Iorgn5.txt` | ok |
| Uninstall VPS box 1 as root: `rm -rf ~/.local/bin/claude` | 0 | `20261230-012039-85S36y.txt` | ok |
| Uninstall VPS box 2 as root: `rm -rf ~/.local/share/claude` | 0 | `20261230-012040-gfgTTq.txt` | ok |
| Uninstall VPS box 3 as root: `rm -rf ~/.claude ~/.claude.json` | 0 | `20261230-012040-BG0ViB.txt` | ok |
| Uninstall VPS box 4 as root: `rm -f ~/i.sh ~/set-up-new-vps.md` | 0 | `20261230-012041-fyzmZC.txt` | ok |
| Uninstall VPS box 5 as root: `rm -rf ~/vb` | 0 | `20261230-012041-DM5SV9.txt` | ok |
| Uninstall VPS box 6 as root: `rm -rf ~/.config/claude-setup` | 0 | `20261230-012042-QVvK19.txt` | ok |
| Uninstall VPS box 1 as cust: `rm -rf ~/.local/bin/claude` | 0 | `20261230-012042-ztf8Nw.txt` | ok |
| Uninstall VPS box 2 as cust: `rm -rf ~/.local/share/claude` | 0 | `20261230-012043-OrGjGr.txt` | ok |
| Uninstall VPS box 3 as cust: `rm -rf ~/.claude ~/.claude.json` | 0 | `20261230-012043-aylUxi.txt` | ok |
| Uninstall VPS box 4 as cust: `rm -f ~/i.sh ~/set-up-new-vps.md` | 0 | `20261230-012044-6Qp5pR.txt` | ok |
| Uninstall VPS box 5 as cust: `rm -rf ~/vb` | 0 | `20261230-012044-e3RujQ.txt` | ok |
| Uninstall VPS box 6 as cust: `rm -rf ~/.config/claude-setup` | 0 | `20261230-012045-DQjdKl.txt` | ok |
| Uninstall Check: `command -v claude` in a login shell | 0 | `20261230-012046-Xg1H2n.txt` | STOP 17: prints /usr/bin/claude (the dnf package from the claude_code role); fixed in the quickstart Check line (#1199) |
| Uninstall phone box 1: set `S` (root login as in step 5) | 0 | `20261230-012100-SecD8M.txt` | ok |
| Uninstall phone box: `K=$(cut -d" " -f2 ~/.ssh/vps.pub)` | 0 | `20261230-012101-TPIaqf.txt` | ok |
| Uninstall phone box: `F=.ssh/authorized_keys` | 0 | `20261230-012102-Kejttl.txt` | ok |
| Uninstall phone box: `R="ssh -i $HOME/.ssh/vps $S"` | 0 | `20261230-012103-OtfJvY.txt` | ok |
| Uninstall phone box: `$R "sed -i ... $F"` as root | 255 | `20261230-012104-W91nDr.txt` | STOP 18: Permission denied (root login off), so the key line stays |
| same box with S = cust login | 0 | `20261230-012105-Y5kW6y.txt` | ok, cust key line removed (container-only retry) |
| Uninstall phone box: `ssh-keygen -R ${S#*@}` | 0 | `20261230-012106-lQUE8K.txt` | ok |
| Uninstall phone box: `rm -f ~/.ssh/vps ~/.ssh/vps.pub` | 0 | `20261230-012106-selhvp.txt` | ok |

## Before and after diff

Saved with a script before step 7 (after sshd was set up) and after the Uninstall: `getent passwd`, `getent group`, `systemctl list-unit-files`, `rpm -qa`, and every file under `/etc` with its sha256 (a marker file was touched before as well: 23 `/etc` files are newer than it). The diff includes the effects of my fixes (marked below).

Accounts (`getent passwd`), after minus before:
- `claude` (uid 1001, home `/home/claude`): made by the `vps_claude_code` role. Stays after the Uninstall.
- `cust` (uid 1000, group `wheel`): made by Fix 4, container prep.
- Groups: new groups `claude`, `cust`; `wheel` now lists `cust`.

Unit files (`systemctl list-unit-files`, state column only, targets and slices left out), after minus before. Nothing removed:
- added: `audit-rules.service` (enabled), `auditd.service` (enabled), `firewalld.service` (enabled), `nftables.service` (disabled), `dbus-org.fedoraproject.FirewallD1.service` (alias), `dnf-system-upgrade.service` (disabled), `dnf-system-upgrade-cleanup.service` (static), `selinux-autorelabel-mark.service` (enabled), `selinux-autorelabel.service` (static).
- The unit files `claude-ssh-rootoff-rollback` (timer) and the linger file are not listed: the timer was cancelled by the role, the linger file is a plain file.

Packages (`rpm -qa`, by name), nothing removed, 62 added: ansible-core, audit, audit-rules, claude-code, dnf-plugins-core, firewalld, git-core, iptables-nft, nftables, libselinux-utils, policycoreutils, openscap, openscap-scanner, scap-security-guide, rhel-system-roles, sudo, rpm-plugin-audit, xmlsec1, nss and 40 libraries (python3-*, libnf*, ipset*, nspr and so on). Of the 62: sudo, dnf-plugins-core, audit, firewalld, libselinux-utils, policycoreutils and rhel-system-roles came from my fixes; the rest came from part 5 (ansible-core, its Python parts, openscap, scap-security-guide, nftables, claude-code and their dependencies). The updates role also upgraded packages that were already there.

`/etc` files: 41 new paths and 11 changed (shadow files, group, passwd, subuid/subgid, ld.so.cache). Nothing removed. Not caused by my fixes: `/etc/ssh/sshd_config.d/01-claude-root-off.conf`, `/etc/yum.repos.d/claude-code.repo`, `/etc/audit/rules.d/custom.rules` and `/etc/audit/*`, `/etc/firewalld/*`, `/etc/systemd/journald.conf.d/99-linux-system-roles-journald.conf`, `/etc/ansible/*`. From my fixes: `/etc/sudoers`, `/etc/sudoers.d/cust`, `/etc/pam.d/sudo*`, `/etc/sudo*.conf` (sudo package and Fix 4), `/etc/sestatus.conf`, `/etc/nftables/*`.

HOME (`ls -la /root /home`, before and after): `/home/claude` and `/home/cust` are new; `/root` gained `.ansible`, `.cache`, `.config`, `.local` (empty or near empty: `.local/state/claude/locks`, `.cache/claude/staging`, `.config`). `/home/cust` kept `.ansible` and `.config`. The Uninstall removed every file the guide names, and left these directories.

So the Uninstall does not leave "no unit, user or file behind" (`wiki/plans/new-customer-deploy.md:37`): after step 10 the accounts, units, packages and `/etc` files above stay. The Uninstall text says step 10 stays, but it does not say the `claude` account, the `claude-code` package and the `claude` command stay, which breaks its own Check (stop 17).

## Stops and fixes

Container-only means: a real VPS image already has the thing or the kernel feature, so it should not stop there. All others look real; the user pass on VPS A confirms.

- Fix 1 (stop 1, step 9: `command not found`, exit 127; real): the installer's PATH line only takes effect in a new login. I did what the guide says (new step 7 login, repeat step 9): prints the version. No guide change needed; the guide already says it. The kept output of box 8d tells the customer to edit a shell config, which the guide does not mention.
- Fix 2 (stop 2, 5b `sudo: command not found`; container-only): the 10-init image has no `sudo`. `dnf -y install sudo`.
- Fix 3 (stop 3, 5c reboot task fails: "Running ansible.builtin.reboot with local connection would reboot the control node"; real unless the image ships `dnf-plugins-core`): in `--check` the "Install the needs-restarting tool" task does not install the plugin, so `dnf needs-restarting -r` exits 1 ("no such command"), which the role reads as "reboot needed". Fix: `dnf -y install dnf-plugins-core`. See also stop 12.
- Fix 4 (stop 4, 5c: "Set vps_admin_user in the private inventory (not root/deploy)"; real, the most important one): the quickstart tells the customer to use `root` when the provider names no user (`customer-quickstart.md:108`), but part 5 says to use "your own login, not root" and says Claude is "already logged in as a normal user in wheel". A customer who logs in as root has no such login. Fix: made a normal login `cust` in `wheel` with passwordless sudo and redid 5a to 5d as `cust` (`cust` stands for the user a provider sets up).
- Fix 5 (stop 5, 5c: `file lookup ... '~/.ssh/authorized_keys'`; container-only): the admin-user role needs the login's `~/.ssh/authorized_keys`. A provider's image has one. Fix: installed the throwaway key there.
- Fix 6 (stop 6, 5c: "Could not find the requested service claude-ssh-rootoff-rollback.timer"; real): in `--check` the task that arms the timer does not run, then the task that stops it fails. Fix: `--skip-tags ssh_root_off` for the dry run only. The real run (5d) includes that role and passed it.
- Fix 7 (stop 7, 5c: "role 'redhat.rhel_system_roles.journald' was not found"; real): 5b installs only `ansible-core`; the roles need `rhel-system-roles` (the e2e test installs it). Fix: `dnf -y install rhel-system-roles`.
- Fix 8 (stop 8, 5c auditd role: "'dict object' has no attribute 'audit'"; container-only): package `audit` absent, and `--check` does not install it. Fix: `dnf -y install audit`.
- Fix 9 (stops 9 and 9b, firewalld not found, then `firewall-cmd --state` fails; container-only): `dnf -y install firewalld`, then `systemctl enable --now firewalld`.
- Fix 10 (stop 10, `getenforce` not found; container-only): `dnf -y install libselinux-utils policycoreutils`.
- Fix 11 (stop 11, 5c: "No package claude-code available"; real): in `--check` the dnf repo file is not written, so the install fails. Also, the role installs a second `claude` (the `claude-code` package at `/usr/bin/claude`) on a VPS where the customer already has the native one. Fix: `--skip-tags claude_code` for the dry run (it then ends `failed=0`, exit 0). The real run installed the package fine.
- Fix 12 (stop 12, 5d: the same reboot failure as stop 3; real if a real update needs a reboot): the first real run applied all updates and `dnf needs-restarting -r` said reboot, but `ansible.builtin.reboot` refuses a local connection. Fix: `--skip-tags updates` (the updates had been applied). On a real VPS with a new kernel, Claude would have to reboot by hand and reconnect.
- Fix 13 (stop 13, `auditd.service` fails to start; container-only: the kernel audit netlink is not available to the container): `--skip-tags auditd`.
- Fix 14 (stop 14, `/etc/selinux/config` missing; container-only): `--skip-tags selinux`.
- Fix 15 (stop 15, `loginctl enable-linger claude` fails, no logind; container-only): created `/var/lib/systemd/linger/claude`, the file the task's `creates` checks.
- Fix 16 (stop 16, Uninstall lead-in "log in with step 7 first"; real): after step 10 `PermitRootLogin no`, so a customer whose `S` is `root@...` cannot log in to run the Uninstall boxes. I ran them with `podman exec` (the provider console, on a real VPS), and the `cust` login also worked over ssh. The Uninstall says "log in with step 7", which no longer works for root.
- Fix 17 (stop 17, Uninstall Check "`command -v claude` prints nothing"; real): prints `/usr/bin/claude`, owned by the `claude-code` package that step 10 installed. The Uninstall's rm boxes only remove the native copy. Not fixed (no guide change in this card); to remove: `sudo dnf -y remove claude-code`.
- Fix 18 (stop 18, phone box `$R "sed -i ... $F"`; real): the key line cannot be removed over ssh as root (stop 16), so it stays in root's `authorized_keys`. I ran the box again with `S` set to the `cust` login; that removed the key from `cust`'s file. Root's `authorized_keys` still has the line (it is unreachable by ssh, but the file keeps the key).

Observation, not a stop: after 5d, `sshd -T` reports `permitrootlogin no` but `passwordauthentication yes`; the quickstart says "passwords are off" after step 10. Part 5 skips the stopgap that "turns password login off at once" (part 3), so this may be only a part 5 gap.

## Not proven here

- Step 10's `claude` box (Claude login). Part 5 stands in for it.
- A reboot, SELinux, auditd, logind and the real firewall: the container has none of them. The user pass on VPS A covers those.
- The `cust` login is my stand-in for the user a provider creates; passwordless sudo is assumed (cloud images do that; a password-sudo user would stop Claude at the first `sudo`).

## Follow-ups (cards, not done here)

1. Part 5: resolve the root-vs-normal-login contradiction (stop 4). Highest value.
2. Part 5b: add `rhel-system-roles` to the install line (stop 7).
3. Part 5c: say what to skip in the dry run, or make the roles check-mode safe (stops 3, 6, 11).
4. Uninstall: log in as the normal user, remove the `claude-code` package or say it stays (stops 16, 17).
