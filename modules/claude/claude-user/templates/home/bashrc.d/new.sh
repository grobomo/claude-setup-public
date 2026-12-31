# shellcheck shell=bash
alias p="vi ~/.bashrc.d/new.sh"
alias pp=". ~/.bashrc.d/new.sh"
# ta [N]: attach to the manager tmux, or follow worker N's log
ta() {
  local n="${1:-1}"
  case "$n" in
    ''|*[!0-9]*|0) echo "ta: N must be a number >= 1" >&2; return 1 ;;
  esac
  if [ "$n" -eq 1 ]; then
    tmux attach -t work
    return
  fi
  local log="${TA_LOG_DIR:-$HOME/.local/state/claude-setup}/as-claude$n.log"
  if [ ! -f "$log" ]; then
    echo "ta: no log for claude$n ($log)" >&2; return 1
  fi
  echo "claude$n has no tmux session; it runs headless tasks; following its log"
  tail -f "$log"
}
