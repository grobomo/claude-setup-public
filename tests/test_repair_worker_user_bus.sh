#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# repair-worker-user-bus.sh (#2287): restart only a refusing bus, one
# line per account, --dry-run changes nothing.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/modules/workers/repair-worker-user-bus.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; echo "  out: $out"; fails=$((fails+1)); fi; }
# Stub: $T/down/ACCOUNT = bus refuses; $T/fixable/ACCOUNT = a restart
# brings it back. Every restart is logged to $T/log.
cat > "$T/run" <<'S'
#!/bin/bash
u=$1; shift
case "$*" in
  "busctl --user status") [ ! -e "$T/down/$u" ] ;;
  "systemctl --user restart dbus-broker.service")
    echo "restart $u" >> "$T/log"
    [ -e "$T/fixable/$u" ] && rm -f "$T/down/$u"; true ;;
  *) echo "unexpected: $*" >> "$T/log"; exit 9 ;;
esac
S
chmod +x "$T/run"; export T REPAIR_RUN=$T/run
reset() { rm -rf "$T/down" "$T/fixable" "$T/log"; mkdir -p "$T/down" "$T/fixable"; : > "$T/log"; }
reset; touch "$T/down/claude3" "$T/fixable/claude3" "$T/down/claude4"
out=$("$S" --dry-run claude2 claude3 claude4 claude5); rc=$?
ok "dry run: one line per account" '[ "$(printf "%s\n" "$out" | wc -l)" = 4 ]'
ok "dry run: says ok / would-restart" '[ "$out" = "$(printf "claude2 ok\nclaude3 would-restart\nclaude4 would-restart\nclaude5 ok")" ]'
ok "dry run: restarts nothing" '[ ! -s "$T/log" ] && [ $rc = 0 ]'
out=$("$S" claude2 claude3 claude4 claude5); rc=$?
ok "run: ok / repaired / still-failing" '[ "$out" = "$(printf "claude2 ok\nclaude3 repaired\nclaude4 still-failing\nclaude5 ok")" ]'
ok "run: restart only refusing accounts" '[ "$(cat "$T/log")" = "$(printf "restart claude3\nrestart claude4")" ]'
ok "run: exit 1 when one still fails" '[ $rc = 1 ]'
reset
out=$("$S" claude2 claude5); rc=$?
ok "all healthy: no restart, exit 0" '[ ! -s "$T/log" ] && [ $rc = 0 ]'
out=$("$S" root 2>&1); rc=$?
ok "other account refused" '[ $rc = 2 ] && [[ $out == *refused* ]]'
out=$("$S" 2>&1); rc=$?
ok "no account: usage" '[ $rc = 2 ]'
if [ $fails = 0 ]; then echo "all ok"; else echo "$fails failed"; exit 1; fi
