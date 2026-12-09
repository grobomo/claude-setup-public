# config-snapshot

Daily snapshot of your Claude Code configs into a **private** GitHub repo, so a new server
can get them back. Only files that changed are committed, with history.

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
step), installs a daily timer, runs one snapshot, and prints a short result.

Run a snapshot any time: `systemctl --user start save-personal-configs.service`.
Log: `~/.cache/claude-setup/config-snapshot.log`.
Undo: `systemctl --user disable --now save-personal-configs.timer`.

Note: without "linger" (`loginctl enable-linger`), user timers only run while you are logged
in; a missed run happens at your next login (`Persistent=true`).

## Tests

`tests/test_save_personal_configs.sh`: offline tests with a fake home folder; set
`SNAPSHOT_TEST_REPO=OWNER/REPO` to also make real commits on a throwaway branch (deleted
afterwards). Proven by deliberate breaks (scan disabled; deletions ignored).

Gotcha: check unit files with a scratch runtime folder, or `systemd-analyze` breaks
`systemctl --user` (see the wiki, Lesson 10):
`XDG_RUNTIME_DIR=$(mktemp -d) systemd-analyze --user verify FILE`

## Restore on a new server (card #41)
    python3 restore-personal-configs.py           # dry run: lists changes
    python3 restore-personal-configs.py --apply   # writes, keeps .bak-TIME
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

    SNAPSHOT_REPO=OWNER/claude-setup-private
    SNAPSHOT_LOCAL_ROOT=~/claude-setup-private/server   (absolute path)
    SNAPSHOT_REPO_PATH=server

A snapshot only adds or changes files under server/, client/ and wiki/ (it
builds on the repo's current tree), so the repo's other files stay.

The installer (v2) writes these. The private repo has server/ (this
server's configs) and client/ (the device you connect from).

Private wiki (SNAPSHOT_WIKI_ROOT, normally ~/<private repo>/wiki):
pages about THIS server's state and open gaps, committed to wiki/.
Scanned for secrets (keys, tokens) only: IPs and host names are
allowed there, since the repo is private.

## Client configs (the device you connect from)

send-client-configs.sh runs ON the client (iSH on a phone, a laptop):
it copies files from your home folder to the server over your normal
SSH login; the nightly snapshot commits them to client/ in the private
repo after the same secrets scan. Default file: .profile. Never sends
private keys. In iSH (two short commands; HOST = your SSH alias):

    D=claude-setup/modules/backup
    D=$D/config-snapshot
    scp HOST:$D/send-client-configs.sh .
    sh send-client-configs.sh HOST

More files any time: `sh send-client-configs.sh HOST .profile .vimrc`
