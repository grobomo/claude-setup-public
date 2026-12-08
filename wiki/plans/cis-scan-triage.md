# Plan: triage of the first CIS scan (2026-12-06)

Status: closed 2026-12-07 (all open items decided; see CLOSED notes).
Step 2 of decision 0009.

## How to read the failures
Many rules check for an explicit setting in a config file, not the
live value. Live values (`/proc/sys`, 2026-12-06): randomize_va_space=2,
tcp_syncookies=1, ip_forward=0, dmesg_restrict=1 are already the CIS
values; writing them to a file only makes them explicit. Real gaps:
rp_filter=0, accept_redirects=1, yama.ptrace_scope=0, suid_dumpable=2.

## Group A: safe, Claude can do (one module, container-tested)
- sysctl (28 rules): one file /etc/sysctl.d/60-cis.conf. Note:
  rootless podman does not need ip_forward (to verify before applying).
  ptrace_scope=1 stops debuggers attaching to other processes (gdb/strace
  -p); fine for this server.
- Kernel modules nobody uses here (13): cramfs, freevxfs, hfs, hfsplus,
  jffs2, usb-storage, firewire-core, atm, can, dccp, rds, sctp, tipc.
  modprobe.d `install X /bin/false` + blacklist.
- Core dumps (3), file permissions on cron/sshd_config/grub (9+3),
  cron.allow/at.allow (3), journald compress/forward (2), rsyslog file
  mode, journald+rsyslog not both active (check which one logs).
- sshd, low risk (8): no empty passwords, no rhosts, no host auth, no
  user env, LogLevel VERBOSE, MaxSessions, MaxStartups, keepalive.
  Same runtime-first + auto-undo method as decision 0019.

## Group B: needs care (lockout or breakage risk)
- sshd_disable_root_login: right, but first prove the user's own key
  login + sudo path works without root.
- faillock deny/unlock (3): a wrong password locks the account; check
  the user logs in by key only.
- accounts_tmout: an idle-shell timeout may close tmux shells Claude
  and the user use. Probably exempt, with a reason.
- configure_custom_crypto_policy_cis: may drop ciphers the user's
  phone SSH app needs. Test the app first.
- /dev/shm noexec,nodev,nosuid (3): usually fine; test podman.
- su restricted to an empty wheel-like group (2): check gsu/sudo
  flow does not use su.
- sudo: use_pty, logfile, reauthentication (3): check the sudo window
  audit still parses sudo's log lines.
- AIDE (file integrity, 4 rules): database build is heavy for 450 MB
  RAM; run it inside the maintenance job only.

## Group C: user's decision
- Password rules (16): only matter if passwords are used at all.
- Login banners (3): wording.
- grub2_password: protects the boot menu; needs a password stored
  somewhere for console recovery.
- selinux_not_disabled: own plan, wiki/plans/selinux.md.
- partition_for_tmp: a separate /tmp partition; on this VPS a tmpfs
  /tmp mount is the realistic option (RAM cost).
- package_sequoia-sq / systemd-journal-remote: installs; rule 6 review.

## Next
1. User answers Group C (questions on the board card).
2. Group A as module `modules/hardening/cis-baseline/`, tests in CI.
3. Group B one item at a time, each with its own check and undo.
4. Re-scan; record counts here.

## User answers (2026-12-06 21:30 CST)
- Password rules (16): leave as is. Exception, user's choice.
- Banners (3): skip unless they add security; they are mainly legal.
  /etc/issue shows OS + kernel only at the local (provider) console.
  Claude's rec: skip. Exception. CLOSED 2026-12-07: user confirmed skip.
- grub2_password: skip (console = provider panel). Exception.
- partition_for_tmp: skip (452 MB RAM). Exception.
- Provider firewall: skip.
