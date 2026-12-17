#!/bin/sh
# install-claude-sudo-window.sh v1
# Installs claude-sudo-window for your user. Run as your normal user
# (asks your sudo password). Safe to re-run: updates the root copy.
#   sh install-claude-sudo-window.sh          install / update
#   sh install-claude-sudo-window.sh undo     remove everything
# Does:
# 1. root-owned copy at /usr/local/sbin/claude-sudo-window (root must
#    own it, so Claude cannot change it later)
# 2. boot cleanup unit (removes a leftover grant at boot)
# 3. short command gsu (gsu [min] | expire | status | plan | audit):
#    root-owned copy in /usr/local/share/claude-sudo-window, linked
#    into ~/.bashrc.d
#    (or prints the line to add to your shell rc if you have none)
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
BIN=/usr/local/sbin/claude-sudo-window
# root-owned copy: you type your sudo password into these commands, so
# the user (= Claude) must not be able to edit them. Limit: Claude can
# still edit ~/.bashrc; the full fix is Claude as its own user (todo).
SHARE=/usr/local/share/claude-sudo-window
CMDS=$SHARE/commands.sh
RC=$HOME/.bashrc.d
[ "$(id -u)" != 0 ] || { echo "Run as your normal user, not root."; exit 1; }

if [ "${1:-install}" = undo ]; then
  sudo "$BIN" expire manual 2>/dev/null || true
  sudo systemctl disable claude-sudo-window-cleanup.service 2>/dev/null || true
  sudo rm -rf "$SHARE"
  sudo rm -f "$BIN" /etc/systemd/system/claude-sudo-window-cleanup.service /etc/claude-sudo-window.conf
  sudo systemctl daemon-reload
  rm -f "$RC/claude-sudo-window-commands.sh"
  echo "removed (logs kept in /var/log/claude-sudo-window)"; exit 0
fi

echo "Installing $BIN (sudo password if asked):"
sudo install -o root -g root -m 0755 "$HERE/claude-sudo-window.sh" "$BIN"
sudo "$BIN" install
sudo install -d -o root -g root -m 0755 "$SHARE"
sudo install -o root -g root -m 0644 "$HERE/shell/claude-sudo-window-commands.sh" "$CMDS"
sudo install -o root -g root -m 0644 "$HERE/shell/user-shortcuts.sh" "$SHARE/user-shortcuts.sh"
if [ -d "$RC" ]; then
  ln -sf "$CMDS" "$RC/claude-sudo-window-commands.sh"
  echo "commands: linked into $RC (new shells; now: . $CMDS)"
else
  echo "Add to your shell rc:  . $CMDS"
fi
echo "Next: gsu   (shows Claude's plan, asks yes)"
