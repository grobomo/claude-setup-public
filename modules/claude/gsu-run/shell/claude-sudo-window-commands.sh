# shellcheck shell=bash
# claude-sudo-window short commands (bash/zsh; sourced from ~/.bashrc.d)
# Installed by install-claude-sudo-window.sh. Change the names here if
# they clash with your own (e.g. "gs" is Ghostscript, so we use gsu).
#   gsu [minutes]   open a window (default 5)
#   gsu expire      close it now (also: gsu close)
#   gsu status | plan | audit
CSW_BIN=${CSW_BIN:-/usr/local/sbin/claude-sudo-window}
gsu() {
  case "${1:-5}" in
    expire|close) sudo "$CSW_BIN" expire manual ;;
    status)       sudo "$CSW_BIN" status ;;
    plan)         less "$HOME/.local/state/claude-setup/sudo-plan.md" ;;
    audit)        less "$HOME/.local/state/claude-setup/sudo-audit-latest.md" ;;
    *[!0-9]*)     echo "usage: gsu [minutes] | expire | status | plan | audit" ;;
    *)            sudo "$CSW_BIN" grant "${1:-5}" ;;
  esac
}
# older names
gsu-status() { gsu status; }
gsu-close()  { gsu expire; }
gsu-plan()   { gsu plan; }
gsu-audit()  { gsu audit; }
# your other shortcuts (#177): list them with `cmds`
CSW_SHORTCUTS=${CSW_SHORTCUTS:-/usr/local/share/claude-sudo-window/user-shortcuts.sh}
# shellcheck disable=SC1090
if [ -r "$CSW_SHORTCUTS" ]; then . "$CSW_SHORTCUTS"; fi
