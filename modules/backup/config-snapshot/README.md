# config-snapshot

Daily snapshot of your Claude Code configs into a **private** GitHub repo, so a new server
can get them back. Only files that changed are committed, with history.

## Parts
- `save-personal-configs.py`: makes the snapshot: copies the files, scans them, commits changes.
- `install-config-snapshot.sh`: checks everything, saves the repo name, removes the old timer and runs one snapshot.

The daily run is the clock user job `modules/clock/user-jobs.d/save-personal-configs` (00:00, system time zone; #2601). It replaced the old `save-personal-configs` timer.
- `restore-personal-configs.py`: puts a snapshot back on a new server (dry run, then `--apply`).
- `send-client-configs.sh`: runs on the client device and copies its files to the server.
- `send-client-configs-daily.sh`: wrapper that sends once a day from the client's profile.
- `tests/`: offline tests for these scripts.

## What is saved

From your home folder: `~/.claude/settings.json`, `~/.claude/CLAUDE.md`,
`~/.claude/keybindings.json`, `~/.claude/skills/` (not `skills/synced/`: built-in skills that
Claude Code downloads itself). Plus anything already in the snapshot folder
(e.g. your `~/.bashrc.d/` files, kept there as the real files).

**Never saved here:** Claude memory and chat history (may hold project details), and logins
or tokens (Claude, gh). Those belong in an encrypted backup.

Before every commit, a scan blocks private keys, tokens (GitHub, Anthropic, AWS), email
addresses, and real-looking IP addresses (documentation IPs like 203.0.113.5 are allowed).

## Install

Needs: python3, the GitHub CLI (`gh`) logged in, a private repo you own.

```
cd ~/claude-setup/modules
cd backup/config-snapshot
R=OWNER/REPO
sh install-config-snapshot.sh $R
```

It checks everything first (and repairs a non-answering `systemctl --user` with one sudo
step), removes the old daily timer (the clock job runs it now), runs one snapshot, and prints a short result.

Run a snapshot any time: `sh ~/claude-setup/modules/clock/user-jobs.d/save-personal-configs`.
Log: `~/.cache/claude-setup/config-snapshot.log`.
Undo: delete `~/.config/claude-setup/snapshot.env`; the daily job then stops with "Need --repo".

Note: the clock runs the job on its first tick at or after 00:00, at most once a day, so a run missed while the clock was down happens at the next tick that day.

## Tests

`tests/test_save_personal_configs.sh`: offline tests with a fake home folder; set
`SNAPSHOT_TEST_REPO=OWNER/REPO` to also make real commits on a throwaway branch (deleted
afterwards). Proven by deliberate breaks (scan disabled; deletions ignored).

Gotcha: check unit files with a scratch runtime folder, or `systemd-analyze` breaks
`systemctl --user` (see the wiki, Lesson 10):
`D=$(mktemp -d); XDG_RUNTIME_DIR=$D systemd-analyze --user verify FILE; rm -rf "$D"`
(an inline `$(mktemp -d)` leaves a folder in /tmp every run, #1016)

## Restore on a new server (card #41)
Dry run (lists changes), then apply
(writes, keeps .bak-TIME):

```
P=restore-personal-configs.py
python3 $P
python3 $P --apply
```
Uses the save script's MAP in reverse: <snapshot>/claude/* ->
~/.claude/, tmux.conf -> ~/.tmux.conf, bashrc.d/personal.sh
-> ~/.bashrc.d/ (claude-setup.sh comes from modules/claude/lock) (files a module installs are left to that module). In settings.json, `~/` becomes
this server's home folder again (the snapshot masked it). Then re-run
the module installers: they rewrite their own hooks and paths.
Tested: a save -> restore round trip gives identical files.

## Where snapshots go (since 2026-12-07)

Your private setup repo (e.g. OWNER/claude-setup-private; decision
0026), never the public project: the project is published, your
configs are not. ~/.config/claude-setup/snapshot.env:

```
SNAPSHOT_REPO=OWNER/PRIVATE_REPO
SNAPSHOT_LOCAL_ROOT=/ABS/PATH/server
SNAPSHOT_REPO_PATH=server
```

PRIVATE_REPO is e.g. claude-setup-private; SNAPSHOT_LOCAL_ROOT is an absolute path, e.g. your home + /claude-setup-private/server.

A snapshot only adds or changes files under server/, client/, wiki/ and people/ (it
builds on the repo's current tree), so the repo's other files stay.

The installer (v2) writes these. The private repo has server/ (this
server's configs) and client/ (the device you connect from).

Private wiki (SNAPSHOT_WIKI_ROOT, normally ~/<private repo>/wiki):
pages about THIS server's state and open gaps, committed to wiki/.
Scanned for secrets (keys, tokens) only: IPs and host names are
allowed there, since the repo is private.

Names files (#238): the comms app's who-is-who lists
(~/.config/claude-setup/comms-people.env and
/etc/claude-setup/wg-people) go to people/, with the same
secrets-only scan. SNAPSHOT_PEOPLE_FILES (colon-separated)
replaces the list. Restore by hand: copy each file back
(the /etc one needs sudo), then restart comms-app.

## Client configs (the device you connect from)

send-client-configs.sh runs ON the client (iSH on a phone, a laptop): it copies files from your home folder to `~/client-configs` in your home on the server, over your normal SSH login. Default file: .profile. Never sends private keys.

The nightly snapshot runs as the Claude login, which cannot read your home (mode 700). Share just that folder with it, read-only, once (no sudo; `CL` = the Claude login's name). On the server, as you:

    CL=claude
    mkdir -p ~/client-configs
    setfacl -m u:$CL:x ~
    A=u:$CL:rX,d:u:$CL:rX
    setfacl -R -m $A ~/client-configs

`x` on your home lets it pass through to the folder but not list your home; `d:` makes new files readable too. The Claude login then sets `SNAPSHOT_CLIENT_ROOT` in `~/.config/claude-setup/snapshot.env` to that folder; the snapshot commits it to client/ in the private repo after the same secrets scan.

In iSH, fetch the scripts from the public repo (HOST = your SSH alias, OWNER = the GitHub account that hosts the public repo):

```
R=https://raw.githubusercontent.com
R=$R/OWNER/claude-setup-public
R=$R/main/modules/backup
R=$R/config-snapshot
wget $R/send-client-configs.sh
sh send-client-configs.sh HOST
```

More files any time: `sh send-client-configs.sh HOST .profile .vimrc`

Send automatically, once a day (#48): iSH runs `~/.profile` each time the app opens (its default launch command is `/bin/login -f root`, and a BusyBox ash login shell reads `$HOME/.profile`). Fetch the daily wrapper next to the sender and add one line to your profile:

    F=send-client-configs-daily.sh
    wget $R/$F
    echo "sh ~/$F HOST" >> ~/.profile

The first open of each day sends; later opens do nothing. A failure prints one line and retries on the next open. The log is `~/.local/state/claude-setup/client-configs.log` (last 200 lines). A hung connection is stopped after 60 s (`SEND_TIMEOUT`).
