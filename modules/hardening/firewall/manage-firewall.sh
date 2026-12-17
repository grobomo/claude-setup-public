#!/bin/sh
# manage-firewall.sh v1
# Makes the firewalld default zone allow only what you chose (default:
# ssh), with a rollback timer so a mistake cannot lock you out.
#
# Usage:  sh manage-firewall.sh COMMAND
#   preflight  check the tools and that ssh would stay open (no root)
#   status     what the zone allows now, and what is recorded to undo
#   plan       show what apply would remove (no root, changes nothing)
#   apply      show the plan, ask for "yes", then do it (root)
#   undo       put back what apply removed (root)
# Allowed services (default "ssh"): FIREWALL_ALLOW="ssh https" sh ...
# Ports and services not on that list are removed from the zone.
#
# Locked out? Wait 3 minutes (runtime change reloads by itself), or use
# your provider's web console: sudo sh manage-firewall.sh undo
#
# Why firewalld: wiki/decisions/0103-firewall-tool-firewalld.md
# (claude-setup). All screen text fits a 38-character-wide phone screen.
#
# Test hooks: FIREWALL_BIN (folder of fake tools), FIREWALL_STATE
# (state folder), FIREWALL_TEST_NOROOT=1 (skip the root check).
set -eu

VER=v1
NAME=manage-firewall.sh
ALLOW=${FIREWALL_ALLOW:-ssh}
STATE=${FIREWALL_STATE:-/var/lib/claude-firewall}
UNIT=firewall-apply-rollback
SECS=180
LINE="======================================"
box() {
  echo; echo "$LINE"
  for t in "$@"; do case $t in sudo\ *) echo "$t" ;; *) echo " $t" ;; esac; done
  echo "$LINE"
}
say() { for t in "$@"; do echo "$t"; done; }
fail() { box "PROBLEM:" "$@"; exit 1; }
usage() {
  box "HOW TO RUN ($NAME $VER)" "" "sh $NAME preflight" \
    "  status | plan | apply | undo"
  exit 2
}

tool() {
  for d in ${FIREWALL_BIN:-} /usr/bin /bin /usr/sbin /sbin; do
    [ -x "$d/$1" ] && { echo "$d/$1"; return 0; }
  done
  command -v "$1" 2>/dev/null || return 1
}
run() { t=$(tool "$1") || fail "Missing tool: $1"; shift; "$t" "$@"; }
need_root() {
  [ "${FIREWALL_TEST_NOROOT:-}" = 1 ] && return 0
  [ "$(id -u)" = 0 ] || fail "Needs root. Run:" "sudo sh $NAME $CMD"
}

# Names only: letters, digits, dash, underscore, slash, dot (no shell tricks).
case $ALLOW in *[!A-Za-z0-9_\ ./-]*|'') echo "bad FIREWALL_ALLOW" >&2; exit 2 ;; esac

in_allow() { # $1 = service or port/proto
  for a in $ALLOW; do [ "$a" = "$1" ] && return 0; done
  return 1
}
has() { # $1 = word, rest = list
  w=$1; shift; for x in "$@"; do [ "$x" = "$w" ] && return 0; done; return 1
}
zone() { run firewall-cmd --get-default-zone; }
svcs() { run firewall-cmd "--zone=$ZONE" --list-services; }
ports() { run firewall-cmd "--zone=$ZONE" --list-ports; }
# Lines "service NAME" / "port P/PROTO" that are open but not allowed.
extras() {
  for s in $(svcs); do in_allow "$s" || echo "service $s"; done
  for p in $(ports); do in_allow "$p" || echo "port $p"; done
}
# Allowed services that are not open yet.
missing() {
  cur=$(svcs)
  for a in $ALLOW; do
    case $a in */*) continue ;; esac
    # shellcheck disable=SC2086
    has "$a" $cur || echo "$a"
  done
}
timer_active() {
  t=$(tool systemctl) || return 1
  "$t" is-active --quiet "$UNIT.timer" 2>/dev/null
}
stop_timer() {
  t=$(tool systemctl) || return 0
  "$t" stop "$UNIT.timer" 2>/dev/null || true
}

CMD=${1:-}
case "$CMD" in preflight|status|plan|apply|undo) ;; *) usage ;; esac
[ $# -le 1 ] || usage

show_plan() {
  box "PLAN: zone $ZONE" "Allowed: $ALLOW"
  m=$(missing); e=$(extras)
  [ -z "$m" ] || { say "Will ADD:"; for x in $m; do say "  service $x"; done; }
  if [ -n "$e" ]; then say "Will REMOVE:"; echo "$e" | sed 's/^/  /'
  else say "Nothing to remove."; fi
  say "Runtime first, ${SECS}s auto-undo," "then saved for reboots."
}

# --- no-root commands
case "$CMD" in
preflight)
  bad=0
  t=$(tool firewall-cmd) || { box "firewall-cmd missing." "Install: sudo dnf install" "firewalld"; exit 1; }
  st=$("$t" --state 2>/dev/null) || st=down
  [ "$st" = running ] || { box "firewalld is not running." "Start: sudo systemctl" "enable --now firewalld"; exit 1; }
  tool systemd-run >/dev/null || { say "Missing systemd-run (no timer)."; bad=1; }
  ZONE=$(zone)
  case " $ALLOW " in *" ssh "*) ;; *) say "ssh is not in the allowed" "list: you could lock yourself out."; bad=1 ;; esac
  [ "$bad" = 0 ] || { box "PREFLIGHT FAILED"; exit 1; }
  box "PREFLIGHT OK" "Zone: $ZONE"
  exit 0 ;;
status)
  t=$(tool firewall-cmd) || fail "Missing tool: firewall-cmd"
  ZONE=$(zone)
  box "FIREWALL STATUS ($VER)" "Zone: $ZONE"
  say "Services: $(svcs)" "Ports: $(ports)"
  [ -f "$STATE/removed" ] && say "Undo has $(wc -l < "$STATE/removed" | tr -d ' ') item(s) saved."
  timer_active && say "Auto-undo timer RUNNING."
  e=$(extras)
  if [ -z "$e" ]; then say "Matches the allowed list."
  else say "Extra open: $(echo "$e" | wc -l | tr -d ' ') (see plan)"; fi
  exit 0 ;;
plan)
  ZONE=$(zone); show_plan; exit 0 ;;
esac

need_root
ZONE=$(zone)
case "$CMD" in
apply)
  case " $ALLOW " in *" ssh "*) ;; *) fail "ssh is not allowed." "Refusing: lockout risk." ;; esac
  [ "$(run firewall-cmd --state)" = running ] || fail "firewalld is not running."
  timer_active && fail "An auto-undo is running." "Wait, or run undo."
  show_plan
  printf 'Type yes to apply: '
  ans=
  read -r ans || true
  [ "$ans" = yes ] || { say "Not applied."; exit 1; }
  e=$(extras); m=$(missing)
  fc=$(tool firewall-cmd) || fail "Missing tool: firewall-cmd"
  su=$(tool systemd-run) || fail "Missing tool: systemd-run"
  "$su" --quiet --unit="$UNIT" --on-active="${SECS}s" "$fc" --reload ||
    fail "Could not start the auto-undo" "timer; nothing changed."
  mkdir -p "$STATE"
  # Record first, so a half-way failure can still be undone.
  { [ ! -f "$STATE/removed" ] || cat "$STATE/removed"; echo "$e"; } |
    awk 'NF && !seen[$0]++' > "$STATE/removed.new"
  mv "$STATE/removed.new" "$STATE/removed"
  rollback() { "$fc" --reload >/dev/null 2>&1 || true; stop_timer; fail "$1" "Reloaded: nothing kept."; }
  for x in $m; do "$fc" "--zone=$ZONE" --add-service="$x" >/dev/null || rollback "Could not add $x."; done
  echo "$e" | while read -r kind item; do
    [ -n "$kind" ] || continue
    "$fc" "--zone=$ZONE" "--remove-$kind=$item" >/dev/null || exit 1
  done || rollback "Could not remove an item."
  now=$(svcs)
  # shellcheck disable=SC2086
  has ssh $now || rollback "ssh is not open after the change."
  "$fc" --runtime-to-permanent >/dev/null || rollback "Could not save."
  stop_timer
  box "APPLIED: zone $ZONE" "Open now: $(svcs)" "" \
    "Test NOW in a NEW ssh session." "To go back:" "sudo sh $NAME undo" ;;
undo)
  [ -f "$STATE/removed" ] || fail "Nothing recorded to undo."
  fc=$(tool firewall-cmd) || fail "Missing tool: firewall-cmd"
  stop_timer
  while read -r kind item; do
    [ -n "$kind" ] || continue
    "$fc" "--zone=$ZONE" "--add-$kind=$item" >/dev/null || fail "Could not re-add $item."
    "$fc" --permanent "--zone=$ZONE" "--add-$kind=$item" >/dev/null || fail "Could not save $item."
  done < "$STATE/removed"
  mv "$STATE/removed" "$STATE/removed.undone"
  box "UNDONE: removed items are" "back, now and at boot." ;;
esac
