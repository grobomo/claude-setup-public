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
    U=https://$G/$P/$N.pub
    curl -fsS $U >>$A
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

## 5. Claude on the VPS itself
Use this part when the Claude that builds is the customer's own
Claude, running on the VPS it sets up. Skip steps 1 and 2: there is
no `keys/NAME.pub` and no root login, because Claude is already
logged in as a normal user in `wheel`. No deploy account is built
here (it is the account a remote builder logs in as), so the runs
below skip it. Steps 3 and 4 are replaced by the steps below.
Each step has a Check and an Undo.

Your `sudo` password (quickstart step 7b) stays with you; Claude
never sees it and `NOPASSWD` is not used. So every box that needs
`sudo` or runs `ansible-playbook` is marked **[customer box]**.
For such a box Claude stops before it, shows it, and waits. You:
1. type `/exit` to leave Claude;
2. paste the box at the VPS prompt, and type the 7b password
   when it asks;
3. type `cd`, then `claude -c` (in this order), and say
   "done". The restart finds the latest chat of the
   folder you are in; a box that changed folder hides it.
Each customer box sets its own variables (`A`, `S`, `R`), so it
works in a fresh prompt. Playbook boxes save their output in a
log under `~/vb`; Claude reads the log (`PLAY RECAP`), so you
need not paste the result back. The other boxes Claude runs.
`V` = the pinned commit the quickstart names, never `main`.

### 5a. Get the builder at the pinned version
    V=COMMIT
    A=https://codeload.github.com
    B=OWNER/claude-setup-public
    mkdir -p ~/vb
    cd ~/vb
    curl -fsSLO $A/$B/tar.gz/$V
    tar -xzf $V

Check: `ls ~/vb` shows the file `$V` and one directory.
Undo: `rm -rf ~/vb`.

### 5b. Install the tools and point the inventory at this host
**[customer box]**, paste it yourself:

    R='ansible-core rhel-system-roles'
    sudo dnf -y install $R
    I=~/.config/claude-setup
    F=$I/vps-inventory.yml
    mkdir -p $I
    cd ~/vb/*/modules/vps-builder
    cp inventory.local.example.yml $F
    sed -i "s/\bUSER\b/$(id -un)/" $F

The `sed` puts your own login in place of the word `USER`
(twice). Run it as yourself, not as root.
Check: `grep -cw USER ~/.config/claude-setup/vps-inventory.yml`
prints `0`; `grep user: ~/.config/claude-setup/vps-inventory.yml`
shows your login, not root; `ansible --version` prints a
version, and `rpm -q rhel-system-roles` a package name
(the dry run and the real run need both).
Undo: **[customer box]**, paste it yourself:

    R='ansible-core rhel-system-roles'
    sudo dnf -y remove $R
    rm -rf ~/.config/claude-setup

### 5c. Dry run
**[customer box]**, paste it yourself:

    cd ~/vb/*/modules/vps-builder
    A=ansible-playbook
    S='--skip-tags deploy_user'
    $A site.yml $S --check --diff \
      --ask-become-pass 2>&1 \
      | tee ~/vb/dry-run.log

Claude reads `~/vb/dry-run.log` and every change it lists.
The run makes none.
Check: `PLAY RECAP` in the log shows `failed=0`.
Undo: nothing to undo, the dry run changes nothing.

### 5d. Real run
Only after the dry run is clean and you have read it. Keep this
session open until it ends: the run changes how you log in.
**[customer box]**, paste it yourself:

    cd ~/vb/*/modules/vps-builder
    A=ansible-playbook
    S='--skip-tags deploy_user'
    $A site.yml $S --ask-become-pass \
      2>&1 | tee ~/vb/real-run.log

Claude reads `~/vb/real-run.log` (`PLAY RECAP`) after you
type `cd`, then restart it with `claude -c`.

Claude then finds the line that starts with `before:` (ansible
may put `"msg": "` in front of it) with this box; any line it
prints counts:

    L=~/vb/real-run.log
    grep -F 'before:' $L

Claude shows the line to you unchanged, in the shape
`before: 7 failing; after: 2 failing`. If the after count is
higher than the before count, or not lower while the before count
is above 0, Claude tells you to stop, change nothing, and ask for
help with the setup issue. You decide; Claude does not undo
anything on its own.

The key-only login starts as a 10-minute trial and undoes
itself unless a key login is seen. Keep the Claude window open
and log in again with your key from a second login (quickstart
step 7) before the trial ends. With one window only: exit, then
log in again with the key within the trial.

Then read the status, **[customer box]**:

    D=/usr/local/sbin
    F=$D/enable-ssh-key-only-login.sh
    sudo sh $F status

Check: it shows `password login: no` and either
`trial: running, key login seen` or `trial: done, change kept`.

Claude looks for the reboot notice, a line that
starts with `reboot by hand:` (ansible puts `msg: ` in front of
it), with this box (any line it prints counts):

    L=~/vb/real-run.log
    grep -F 'reboot by hand:' $L

If it prints a line, reboot only once the status says `trial: done, change kept`.
Paste this **[customer box]**:

    sudo systemctl reboot

Then log in again (quickstart step 7). The reboot ended the
`setup` session, so paste this box to start it again (the later
boxes of part 5 then run inside it, as in quickstart step 10):

    tmux new -s setup

In it type `cd`, then start Claude with `claude -c`.

If the notice is the SELinux one and the quickstart step 7 login
fails, wait a few minutes (the box relabels its files) and repeat
quickstart step 7.

Then run 5c again; it shows `changed=0`.
If the new login fails: wait for the trial to end (it undoes
itself), or paste this **[customer box]**:

    D=/usr/local/sbin
    F=$D/enable-ssh-key-only-login.sh
    sudo sh $F undo

Undo: one component at a time, with its role's undo in the
[vps-builder README](../../modules/vps-builder/README.md); a full
rebuild from the provider's image is the last resort.

## If the host key changes later
Stop. A reinstall makes new host keys; so does someone else
answering at that address. Claude never accepts a new key on its own
(lesson 63): you confirm the reinstall first.
