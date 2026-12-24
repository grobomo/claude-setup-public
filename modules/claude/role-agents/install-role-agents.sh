#!/bin/sh
# deploy-rerun: run
# Install (or roll back) the role-agent systemd user timers (#991).
# User level, no root. Plan: wiki/plans/role-agents.md (phase 6).
#
#   sh install-role-agents.sh [--dry-run]
#   sh install-role-agents.sh --uninstall [--dry-run]
#
# Env (tests): UNIT_DIR (default ~/.config/systemd/user),
# STATE_DIR (default ~/.local/state/claude-setup), SYSTEMCTL.
set -eu
D=$(cd "$(dirname "$0")" && pwd)
UNIT_DIR=${UNIT_DIR:-$HOME/.config/systemd/user}
STATE_DIR=${STATE_DIR:-$HOME/.local/state/claude-setup}
SYSTEMCTL=${SYSTEMCTL:-systemctl}
NAMES=""
# Folded into ci-health.timer (#1889) and into the clock (#2529): an
# install over an old one stops and removes these units.
# role-agent-planner: the clock since #2611.
RETIRED="watch-ci-failures role-agent-ci finish-deploy-requests role-agent-planner"
# The shipped units point at ~/claude-setup; use this checkout instead.
OLD='%h/claude-setup/modules/claude/role-agents'
# Units may name the repo root: rewrite that too.
ROOT=${D%/modules/claude/role-agents}
OLDROOT='%h/claude-setup'

mode=install
dry=
for a in "$@"; do
  case $a in
    --dry-run) dry=1 ;;
    --uninstall) mode=uninstall ;;
    *) echo "usage: $0 [--uninstall] [--dry-run]" >&2; exit 2 ;;
  esac
done

# run CMD...: print it; run it unless --dry-run
run() {
  echo "+ $*"
  [ -n "$dry" ] || "$@"
}
sc() { run "$SYSTEMCTL" --user "$@"; }

if [ "$mode" = install ]; then
  if [ -e "$STATE_DIR/STOP-ALL" ]; then
    echo "STOP-ALL exists in $STATE_DIR: not installing" >&2
    exit 1
  fi
  case $D in *[!A-Za-z0-9_./-]*)
    echo "path has odd characters, refusing: $D" >&2; exit 1 ;;
  esac
  changed=
  [ -n "$dry" ] || mkdir -p "$UNIT_DIR"
  for n in $NAMES; do
    for ext in service timer; do
      src=$D/$n.$ext
      dst=$UNIT_DIR/$n.$ext
      [ -f "$src" ] || { echo "missing $src" >&2; exit 1; }
      new=$(sed -e "s|$OLD|$D|g" -e "s|$OLDROOT|$ROOT|g" "$src")
      if [ -f "$dst" ] && [ "$(cat "$dst")" = "$new" ]; then
        echo "same: $dst"
        continue
      fi
      echo "write: $dst"
      changed=1
      [ -n "$dry" ] || printf '%s\n' "$new" > "$dst"
    done
  done
  for n in $RETIRED; do
    [ -f "$UNIT_DIR/$n.timer" ] || [ -f "$UNIT_DIR/$n.service" ] || continue
    sc disable --now "$n.timer" || true
    echo "remove: $UNIT_DIR/$n.timer $UNIT_DIR/$n.service"
    [ -n "$dry" ] || rm -f "$UNIT_DIR/$n.timer" "$UNIT_DIR/$n.service"
    changed=1
  done
  # Reload only when a unit file changed (a second install is a no-op).
  [ -z "$changed" ] || sc daemon-reload
  # enable --now is idempotent; it also repairs a disabled timer.
  for n in $NAMES; do sc enable --now "$n.timer"; done
else
  for n in $NAMES; do sc disable --now "$n.timer"; done
  for n in $NAMES; do
    for ext in timer service; do
      echo "remove: $UNIT_DIR/$n.$ext"
      [ -n "$dry" ] || rm -f "$UNIT_DIR/$n.$ext"
    done
  done
  sc daemon-reload
fi
[ -z "$dry" ] || echo "(dry run: nothing changed)"
