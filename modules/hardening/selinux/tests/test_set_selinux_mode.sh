#!/bin/sh
# Tests set-selinux-mode.sh with FAKE SELinux tools and a config copy.
# Safe anywhere: changes nothing on the machine (CI cannot run SELinux,
# so the real test is the server itself; see wiki/plans/selinux.md).
# Checks are strings run later by eval (SC2016, SC2034 expected).
# shellcheck disable=SC2016,SC2034
H=$(cd "$(dirname "$0")/.." && pwd)/set-selinux-mode.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
B=$T/bin; mkdir -p "$B"
export SELINUX_BIN="$B" SELINUX_CONFIG="$T/config" SELINUX_TEST_NOROOT=1
export SELINUX_CMDLINE="$T/cmdline" SELINUX_ROOTDIR="$T/root" STATE="$T"
mkdir -p "$T/root"

# Fakes. State: $T/live (mode), $T/timer (rollback armed), $T/avc (count).
cat > "$B/getenforce" <<'EOF'
#!/bin/sh
cat "$STATE/live"
EOF
cat > "$B/setenforce" <<'EOF'
#!/bin/sh
[ "$(cat "$STATE/live")" = Disabled ] && { echo "disabled" >&2; exit 1; }
case $1 in 1) echo Enforcing ;; 0) echo Permissive ;; esac > "$STATE/live"
EOF
cat > "$B/fixfiles" <<'EOF'
#!/bin/sh
[ "$*" = "-F onboot" ] && touch "$SELINUX_ROOTDIR/.autorelabel"
EOF
cat > "$B/ausearch" <<'EOF'
#!/bin/sh
n=$(cat "$STATE/avc" 2>/dev/null || echo 0)
[ "$n" = 0 ] && { echo "<no matches>" >&2; exit 1; }
i=0; while [ $i -lt "$n" ]; do
  echo 'type=AVC msg=audit(1.1:1): avc: denied { read } comm="x" scontext=a tcontext=b tclass=file'
  i=$((i+1)); done
EOF
cat > "$B/systemd-run" <<'EOF'
#!/bin/sh
[ -n "${FAIL_RUN:-}" ] && exit 1
echo "$*" > "$STATE/timer"
EOF
cat > "$B/systemctl" <<'EOF'
#!/bin/sh
case $1 in is-active) [ -f "$STATE/timer" ] ;; stop) rm -f "$STATE/timer" ;; esac
EOF
chmod +x "$B"/*

pass=0; fail=0
ok() { pass=$((pass+1)); echo "ok   $1"; }
bad() { fail=$((fail+1)); echo "FAIL $1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
reset() { # $1 live mode, $2 config mode
  echo "$1" > "$T/live"
  printf '# comment\nSELINUX=%s\nSELINUXTYPE=targeted\n' "$2" > "$T/config"
  rm -f "$T/timer" "$T/avc" "$T/root/.autorelabel" "$T/config.bak-"*
  : > "$T/cmdline"
}
s() { sh "$H" "$@" > "$T/out" 2>&1; echo $? > "$T/rc"; cat "$T/out" >> "$T/all"; }
rc() { cat "$T/rc"; }
conf() { sed -n 's/^SELINUX=//p' "$T/config"; }
live() { cat "$T/live"; }

# usage
reset Permissive permissive
s; check "no command -> usage (2)" '[ $(rc) = 2 ]'
s bogus; check "bad command -> 2" '[ $(rc) = 2 ]'
s enforcing 0; check "MIN 0 -> 2" '[ $(rc) = 2 ]'
s enforcing 61; check "MIN 61 -> 2" '[ $(rc) = 2 ]'
s undo 5; check "extra arg -> 2" '[ $(rc) = 2 ]'

# status
reset Disabled disabled; echo "ro selinux=0 quiet" > "$T/cmdline"
s status
check "status ok" '[ $(rc) = 0 ]'
check "status shows live+config" 'grep -q "Now (live):    Disabled" $T/out && grep -q "Config (boot): disabled" $T/out'
check "status sees selinux=0" 'grep -q "selinux=0" $T/out'

# disabled -> permissive (needs reboot + relabel)
reset Disabled disabled
s permissive
check "permissive from disabled ok" '[ $(rc) = 0 ]'
check "config permissive" '[ "$(conf)" = permissive ]'
check "SELINUXTYPE untouched" 'grep -q "^SELINUXTYPE=targeted" $T/config'
check "relabel scheduled" '[ -e $T/root/.autorelabel ]'
check "backup kept" 'grep -q "^SELINUX=disabled" $T/config.bak-set-selinux-mode.sh'
check "says reboot" 'grep -q "Reboot now" $T/out'
s status; check "status: relabel pending" 'grep -q "Relabel pending" $T/out'

# enforcing trial
reset Permissive permissive
s enforcing 5
check "trial ok" '[ $(rc) = 0 ]'
check "live enforcing" '[ "$(live)" = Enforcing ]'
check "config NOT changed" '[ "$(conf)" = permissive ]'
check "timer armed 5m, runs setenforce 0" 'grep -q -- "--on-active=5m" $T/timer && grep -q "setenforce 0" $T/timer'
s status; check "status: trial running" 'grep -q "TRIAL running" $T/out'
s enforcing; check "second trial refused" '[ $(rc) = 1 ]'
s confirm
check "confirm ok" '[ $(rc) = 0 ]'
check "confirm: config enforcing" '[ "$(conf)" = enforcing ]'
check "confirm: timer stopped" '[ ! -f $T/timer ]'

# refusals
reset Disabled disabled; s enforcing
check "enforcing from Disabled refused" '[ $(rc) = 1 ] && [ "$(live)" = Disabled ]'
reset Permissive permissive; echo 3 > "$T/avc"; s enforcing
check "refused with 3 denials" '[ $(rc) = 1 ] && grep -q "Denials since boot: 3" $T/out && [ "$(live)" = Permissive ]'
FORCE=1 s enforcing
check "FORCE=1 overrides" '[ $(rc) = 0 ] && [ "$(live)" = Enforcing ]'
reset Permissive permissive; FAIL_RUN=1 s enforcing
check "no timer -> nothing changed" '[ $(rc) = 1 ] && [ "$(live)" = Permissive ]'
reset Permissive permissive; s confirm
check "confirm while permissive refused" '[ $(rc) = 1 ] && [ "$(conf)" = permissive ]'

# undo and enforcing -> permissive
reset Enforcing enforcing; echo x > "$T/timer"; s undo
check "undo: live+config permissive, timer gone" '[ $(rc) = 0 ] && [ "$(live)" = Permissive ] && [ "$(conf)" = permissive ] && [ ! -f $T/timer ]'
reset Enforcing enforcing; s permissive
check "permissive from enforcing" '[ $(rc) = 0 ] && [ "$(live)" = Permissive ] && [ "$(conf)" = permissive ] && [ ! -e $T/root/.autorelabel ]'

# denials
reset Permissive permissive; s denials
check "denials: 0" 'grep -q "DENIALS SINCE BOOT: 0" $T/out'
echo 2 > "$T/avc"; s denials
check "denials: 2 + summary" 'grep -q "DENIALS SINCE BOOT: 2" $T/out && grep -q "2 comm=\"x\"" $T/out'

# root check (real id): non-root without the test flag is refused
if [ "$(id -u)" != 0 ]; then
  reset Permissive permissive
  SELINUX_TEST_NOROOT='' s permissive
  check "non-root refused, nothing changed" '[ $(rc) = 1 ] && grep -q "Needs root" $T/out && [ "$(conf)" = permissive ]'
fi

# phone width: every screen line <= 38 chars
w=$(awk "length > 38" "$T/all" | head -1)
[ -n "$w" ] && echo "too wide: $w"
check "all screens fit 38 chars" '[ -z "$w" ]'

echo "passed $pass, failed $fail"
[ $fail = 0 ]
