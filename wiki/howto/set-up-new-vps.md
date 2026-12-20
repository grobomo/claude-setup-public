# Set up a new VPS
<!-- Index: Set up a new VPS || add Claude's key in 7 short lines, then the builder (#68) -->

From "bought a VPS" to "secured to our standard". Plan and design:
[vps-builder](../plans/vps-builder.md), [0029](../decisions/0029-ansible-for-vps-builder.md).
Tested on: AlmaLinux 10.2 (vps2, 2026-12-08).

## 1. Claude: make the server's key (before you create the VPS)
Claude makes a new key for this server only (`NAME`, e.g. vps3),
and publishes the PUBLIC half as `keys/NAME.pub` in the public repo.

## 2. You: create the VPS, then add Claude's key
Pick AlmaLinux 10. Log in as root (provider console, or ssh with the
password the provider gave you). Paste these lines one at a time;
each is a complete command. `OWNER` = the GitHub account of the
public repo, `NAME` = the server name from step 1.

    N=NAME
    G=raw.githubusercontent.com/OWNER
    P=claude-setup-public/main/keys
    A=~/.ssh/authorized_keys
    mkdir -p -m 700 ~/.ssh
    curl -fsS https://$G/$P/$N.pub >>$A
    chmod 600 $A

Check: `tail -1 $A` shows a line starting `ssh-ed25519`. Then tell
Claude the server's IP.

## 3. Claude: first contact
- Records the server's host key on first login. If the provider's
  console shows the host key fingerprint, compare them.
- Turns password login off at once (stopgap, 3-minute auto-undo,
  confirmed only after a fresh key login works).
- Read-only survey: OS, updates, firewall, SELinux, users.

## 4. Claude: build (vps-builder)
Dry run first (`--check --diff`: shows every change, makes none),
then the real run, one component at a time if needed (`--tags`).
Proof: the OpenSCAP CIS scan before and after.

## If the host key changes later
Stop. A reinstall makes new host keys; so does someone else
answering at that address. Claude never accepts a new key on its own
(lesson 63): you confirm the reinstall first.
