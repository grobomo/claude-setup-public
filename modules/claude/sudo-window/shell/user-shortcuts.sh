# shellcheck shell=bash
# Your short commands (#177). Installed as a root-owned copy next to
# claude-sudo-window-commands.sh, which sources it, so Claude cannot
# change your shell setup without a gsu run you said yes to.
# Each "#: NAME  TEXT" line documents one shortcut; `cmds` prints
# them. Every command Claude asks you to run gets a line here.
CSW_SHORTCUTS=${CSW_SHORTCUTS:-/usr/local/share/claude-sudo-window/user-shortcuts.sh}

#: cmds      list all shortcuts
cmds() { sed -n 's/^#: //p' "$CSW_SHORTCUTS"; }

#: gsu       run Claude's plan (gsu help: see the
#:           sudo-window README)

#: claude2   switch to Claude2's account
#:           (= sudo -iu claude2); exit = back
# "claude2" after -iu is the user name, not this function
# shellcheck disable=SC2032,SC2033
claude2() { sudo -iu claude2 "$@"; }
