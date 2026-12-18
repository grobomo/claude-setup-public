# 0008 SSH: keys only, no root login
<!-- Index: 0008 SSH: keys only, no root login -->

Date: 2026-12-06. Status: accepted (user request); details in the setup plan.

## Context

- `sshd_config` was edited to `PermitRootLogin yes` and `PasswordAuthentication yes`
  (see the server change log). `AllowUsers <user>` already blocks root in practice.
- The SSH log shows constant password guessing from many IPs.
- Community (r/linuxadmin, 2026-12): a recent OpenSSH password-bypass bug (CVE-2026-123158)
  hit musl-libc systems; common advice was "disable password authentication, regardless".
  Not affected here (`ldd --version`: GNU libc 2.39), but it shows why passwords are a liability.
- The user uses SSH only from a phone.

## Decision

Override file `/etc/ssh/sshd_config.d/10-hardening.conf`:

```
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
AllowUsers <user>
MaxAuthTries 3
ClientAliveInterval 60
ClientAliveCountMax 3
```

The last two drop dead connections after about 3 minutes, so sessions like the one stranded
on 2026-12-05 are cleaned up.

## Why an override file

- The main file includes `sshd_config.d/*.conf` on line 15, before its own settings, and
  for sshd the first value found for a keyword is used (**UNVERIFIED** from memory; confirm
  with `sudo sshd -T` after applying).
- Named `10-` to sort before the distribution's own override files (likely `50-redhat.conf`;
  the folder is unreadable without sudo).
- The package's main file stays untouched, so updates do not conflict.

## Safety (lock-out prevention)

1. Install the key and test a key login in a **new** session before turning passwords off.
2. Validate the config (`sshd -t`) before applying; reload, not restart (open sessions survive).
3. Keep the current session open until a new key login works.
4. Two keys: the phone's key (iSH app), plus a backup key whose private half lives only in the
   user's password manager (a lost phone must not mean a lost server).
5. Last resort: the provider's web console (VNC); user confirmed it exists (2026-12-06).
6. Rollback: delete the override file and reload sshd.
