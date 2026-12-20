#!/bin/sh
# Tests setup-earlyoom.sh with FAKE dnf/systemctl/rpm and a fake
# root dir (EO_ROOT). Safe anywhere: changes nothing on the machine.
# shellcheck disable=SC2015,SC2016
S=$(cd "$(dirname "$0")/.." && pwd)/setup-earlyoom.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export EO_ROOT="$T/root" EO_TEST_NOROOT=1 EO_UID=1234
export DNF="$T/dnf" SYSTEMCTL="$T/systemctl" RPM="$T/rpm"
# Fakes log every call; fake dnf install creates (if absent, as rpm keeps edited configs) the package config,
# fake dnf remove leaves a modified config as .rpmsave (like rpm).
cat > "$DNF" <<'EOS'
#!/bin/sh
T=$(dirname "$0"); echo "dnf $*" >> "$T/calls"
C=$EO_ROOT/etc/default/earlyoom
case $2 in
install) mkdir -p "$(dirname "$C")"; [ -f "$C" ] || echo 'EARLYOOM_ARGS="-m 4"' > "$C"
  touch "$T/pkg" ;;
remove) rm -f "$T/pkg"; [ -f "$C" ] && mv "$C" "$C.rpmsave" ;;
esac
EOS
echo 'echo "systemctl $*" >> "$(dirname "$0")/calls"' > "$SYSTEMCTL"
echo '[ -f "$(dirname "$0")/pkg" ]' > "$RPM"
chmod +x "$DNF" "$SYSTEMCTL" "$RPM"
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails+1)); }
chk() { # name cmd...: pass when cmd succeeds
  n=$1; shift; if "$@"; then ok "$n"; else bad "$n"; fi
}
C=$EO_ROOT/etc/default/earlyoom
U=$EO_ROOT/etc/systemd/system/user@1234.service.d/50-claude-oom.conf
L=$EO_ROOT/etc/systemd/system/user-1234.slice.d/50-claude-oom.conf
sh "$S" install mgr > "$T/out" 2>&1 || { bad "install runs"; cat "$T/out"; }
chk "pinned package" grep -q 'dnf -y install earlyoom-1.9.0$' "$T/calls"
chk "config has avoid sshd" grep -q -- "--avoid '.*sshd" "$C"
chk "config has thresholds" grep -q -- '-m 8,4 -s 30,15' "$C"
chk "config avoids systemd" grep -q -- "--avoid '.*|systemd|" "$C"
chk "config avoids comms app" grep -q -- "--avoid '.*|serve-comms-app)" "$C"
chk "prefer is test tools" grep -q -- "--prefer '^(pytest" "$C"
chk "orig config saved" grep -q 'EARLYOOM_ARGS="-m 4"' "$T/root/var/lib/claude-earlyoom/default.orig"
chk "adjust drop-in" grep -q '^OOMScoreAdjust=-500$' "$U"
chk "memorylow drop-in" grep -q '^MemoryLow=400M$' "$L"
chk "service enabled now" grep -q 'systemctl enable --now earlyoom.service' "$T/calls"
chk "status ours" sh -c "sh '$S' status | grep -q 'package=yes.*config=ours'"
# Idempotent: a second install keeps the ORIGINAL saved copy.
sh "$S" install mgr > /dev/null 2>&1
chk "orig not overwritten" grep -q 'EARLYOOM_ARGS="-m 4"' "$T/root/var/lib/claude-earlyoom/default.orig"
# A package upgrade may put a fresh default config back: the saved
# original must still win (it is the one rollback restores).
echo 'EARLYOOM_ARGS="-m 99"' > "$C"
sh "$S" install mgr > /dev/null 2>&1
chk "orig kept after config reset" grep -q 'EARLYOOM_ARGS="-m 4"' "$T/root/var/lib/claude-earlyoom/default.orig"
# Rollback
: > "$T/calls"
sh "$S" rollback > "$T/out" 2>&1 || { bad "rollback runs"; cat "$T/out"; }
chk "service disabled first" sh -c "head -1 '$T/calls' | grep -q 'disable --now earlyoom.service'"
chk "package removed" grep -q 'dnf -y remove earlyoom' "$T/calls"
chk "orig config restored" grep -q 'EARLYOOM_ARGS="-m 4"' "$C"
chk "no rpmsave left" test ! -e "$C.rpmsave"
chk "drop-ins gone" test ! -e "$U" -a ! -e "$L"
chk "drop-in dirs gone" test ! -d "$T/root/etc/systemd/system/user@1234.service.d"
chk "orig copy removed" test ! -e "$T/root/var/lib/claude-earlyoom/default.orig"
sh "$S" rollback > /dev/null 2>&1; chk "rollback twice ok" test $? = 0
# Rollback must not touch a drop-in we did not write.
mkdir -p "$(dirname "$U")"; echo '[Service]' > "$U"
sh "$S" rollback > /dev/null 2>&1
chk "foreign drop-in kept" test -f "$U"
# Dry run changes nothing; bad input is refused.
rm -rf "$EO_ROOT"; : > "$T/calls"
sh "$S" install mgr --dry-run > /dev/null 2>&1
chk "dry-run writes nothing" test ! -e "$C" -a ! -s "$T/calls"
sh "$S" install > /dev/null 2>&1; chk "install needs user" test $? != 0
sh "$S" bogus > /dev/null 2>&1; chk "bad command refused" test $? != 0
PKG_VERSION='1.9;rm' sh "$S" install mgr > /dev/null 2>&1
chk "bad version refused" test $? != 0
EO_TEST_NOROOT="" sh "$S" install mgr > /dev/null 2>&1
chk "non-root refused" test $? != 0
echo "$fails failed"; [ "$fails" = 0 ]
