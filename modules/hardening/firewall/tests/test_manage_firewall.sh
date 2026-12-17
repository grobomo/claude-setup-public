#!/bin/sh
# Tests manage-firewall.sh with a FAKE firewall-cmd that keeps a runtime and
# a permanent zone in files. Safe anywhere: changes nothing on the machine.
# Checks are strings run later by eval (SC2016, SC2034 expected).
# shellcheck disable=SC2016,SC2034
H=$(cd "$(dirname "$0")/.." && pwd)/manage-firewall.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
B=$T/bin; mkdir -p "$B"
export FIREWALL_BIN="$B" FIREWALL_STATE="$T/state" FIREWALL_TEST_NOROOT=1 FW="$T/fw"

# Fake state in $FW: rt.services pm.services rt.ports pm.ports (one word per line).
cat > "$B/firewall-cmd" <<'EOF2'
#!/bin/sh
perm=0; zone=; op=
for a in "$@"; do case $a in
  --permanent) perm=1 ;; --zone=*) zone=${a#--zone=} ;; *) op=$a ;; esac; done
f() { if [ "$perm" = 1 ]; then echo "$FW/pm.$1"; else echo "$FW/rt.$1"; fi; }
case $op in
  --state) [ -f "$FW/down" ] && { echo "not running"; exit 252; }; echo running ;;
  --get-default-zone) echo public ;;
  --list-services) tr '\n' ' ' < "$(f services)"; echo ;;
  --list-ports) tr '\n' ' ' < "$(f ports)"; echo ;;
  --add-service=*) echo "${op#*=}" >> "$(f services)" ;;
  --add-port=*) echo "${op#*=}" >> "$(f ports)" ;;
  --remove-service=*)
    [ -n "${FAIL_REMOVE:-}" ] && exit 1
    [ -n "${DROP_SSH:-}" ] && { grep -vx ssh "$(f services)" > "$FW/x"; mv "$FW/x" "$(f services)"; }
    grep -vx "${op#*=}" "$(f services)" > "$FW/x"; mv "$FW/x" "$(f services)" ;;
  --remove-port=*) grep -vx "${op#*=}" "$(f ports)" > "$FW/x"; mv "$FW/x" "$(f ports)" ;;
  --runtime-to-permanent) cp "$FW/rt.services" "$FW/pm.services"; cp "$FW/rt.ports" "$FW/pm.ports" ;;
  --reload) echo reload >> "$FW/log"; cp "$FW/pm.services" "$FW/rt.services"; cp "$FW/pm.ports" "$FW/rt.ports" ;;
esac
EOF2
cat > "$B/systemd-run" <<'EOF2'
#!/bin/sh
[ -n "${FAIL_RUN:-}" ] && exit 1
echo "$*" > "$FW/timer"
EOF2
cat > "$B/systemctl" <<'EOF2'
#!/bin/sh
case $1 in is-active) [ -f "$FW/timer" ] ;; stop) rm -f "$FW/timer" ;; esac
EOF2
chmod +x "$B"/*

pass=0; fail=0
ok() { pass=$((pass+1)); echo "ok   $1"; }
bad() { fail=$((fail+1)); echo "FAIL $1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
reset() { # $@ = services open at start
  rm -rf "$T/fw" "$T/state"; mkdir -p "$T/fw"
  for k in rt pm; do
    printf '%s\n' "$@" > "$T/fw/$k.services"; : > "$T/fw/$k.ports"
  done
}
s() { sh "$H" "$@" > "$T/out" 2>&1; echo $? > "$T/rc"; cat "$T/out" >> "$T/all"; }
sy() { echo yes | sh "$H" "$@" > "$T/out" 2>&1; echo $? > "$T/rc"; cat "$T/out" >> "$T/all"; }
rc() { cat "$T/rc"; }
rt() { sort "$T/fw/rt.$1" | tr '\n' ' '; }
pm() { sort "$T/fw/pm.$1" | tr '\n' ' '; }

# usage
reset ssh
s; check "no command -> 2" '[ $(rc) = 2 ]'
s bogus; check "bad command -> 2" '[ $(rc) = 2 ]'
s undo x; check "extra arg -> 2" '[ $(rc) = 2 ]'
FIREWALL_ALLOW='ssh;rm' s status; check "bad FIREWALL_ALLOW -> 2" '[ $(rc) = 2 ]'

# preflight
s preflight; check "preflight ok" '[ $(rc) = 0 ] && grep -q "PREFLIGHT OK" $T/out'
touch "$T/fw/down"; s preflight
check "preflight: firewalld down -> 1" '[ $(rc) = 1 ] && grep -q "not running" $T/out'
reset ssh; FIREWALL_ALLOW=https s preflight
check "preflight: ssh not allowed -> 1" '[ $(rc) = 1 ]'

# plan and status change nothing
reset ssh cockpit dhcpv6-client
s plan
check "plan lists removals" '[ $(rc) = 0 ] && grep -q "service cockpit" $T/out && grep -q "service dhcpv6-client" $T/out'
check "plan changes nothing" '[ "$(rt services)" = "cockpit dhcpv6-client ssh " ]'
s status; check "status shows extras" 'grep -q "Extra open: 2" $T/out'

# apply
sy apply
check "apply ok" '[ $(rc) = 0 ] && grep -q "APPLIED" $T/out'
check "runtime: ssh only" '[ "$(rt services)" = "ssh " ]'
check "permanent: ssh only" '[ "$(pm services)" = "ssh " ]'
check "timer stopped after success" '[ ! -f $T/fw/timer ]'
check "removed items recorded" 'grep -qx "service cockpit" $T/state/removed'
s status; check "status: matches" 'grep -q "Matches the allowed list" $T/out'

# undo
s undo
check "undo ok" '[ $(rc) = 0 ] && [ "$(rt services)" = "cockpit dhcpv6-client ssh " ] && [ "$(pm services)" = "cockpit dhcpv6-client ssh " ]'
s undo; check "second undo: nothing recorded -> 1" '[ $(rc) = 1 ]'

# extra port removed too, ssh added when missing
reset http; echo 8080/tcp > "$T/fw/rt.ports"; echo 8080/tcp > "$T/fw/pm.ports"
sy apply
check "port removed, ssh added" '[ $(rc) = 0 ] && [ "$(rt services)" = "ssh " ] && [ -z "$(rt ports)" ] && [ -z "$(pm ports)" ]'

# allowed list keeps https
reset ssh https cockpit; FIREWALL_ALLOW="ssh https" sy apply
check "custom allow keeps https" '[ "$(pm services)" = "https ssh " ]'

# refusals
reset ssh cockpit; echo no | sh "$H" apply > "$T/out" 2>&1; echo $? > "$T/rc"
check "answer not yes -> nothing changed" '[ $(rc) = 1 ] && [ "$(rt services)" = "cockpit ssh " ] && [ ! -f $T/fw/timer ]'
reset ssh cockpit; FAIL_RUN=1 sy apply
check "no timer -> nothing changed" '[ $(rc) = 1 ] && [ "$(rt services)" = "cockpit ssh " ]'
reset ssh cockpit; FIREWALL_ALLOW=https sy apply
check "ssh not allowed -> refused" '[ $(rc) = 1 ] && grep -q "lockout risk" $T/out && [ "$(rt services)" = "cockpit ssh " ]'
reset ssh cockpit; FAIL_REMOVE=1 sy apply
check "remove fails -> reload, nothing kept" '[ $(rc) = 1 ] && grep -q reload $T/fw/log && [ "$(pm services)" = "cockpit ssh " ] && [ ! -f $T/fw/timer ]'
reset ssh cockpit; DROP_SSH=1 sy apply
check "ssh lost after change -> reload, nothing kept" '[ $(rc) = 1 ] && grep -q "ssh is not open" $T/out && grep -q reload $T/fw/log && [ "$(pm services)" = "cockpit ssh " ] && [ "$(rt services)" = "cockpit ssh " ]'
reset ssh cockpit; echo x > "$T/fw/timer"; sy apply
check "timer running -> refused" '[ $(rc) = 1 ] && [ "$(rt services)" = "cockpit ssh " ]'

# root check (real id)
if [ "$(id -u)" != 0 ]; then
  reset ssh cockpit
  FIREWALL_TEST_NOROOT='' sy apply
  check "non-root refused" '[ $(rc) = 1 ] && grep -q "Needs root" $T/out && [ "$(rt services)" = "cockpit ssh " ]'
fi

# phone width
w=$(awk "length > 38" "$T/all" | head -1)
[ -n "$w" ] && echo "too wide: $w"
check "all screens fit 38 chars" '[ -z "$w" ]'

echo "passed $pass, failed $fail"
[ $fail = 0 ]
