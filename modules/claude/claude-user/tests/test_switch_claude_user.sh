#!/bin/sh
# Tests switch-claude-user.sh with fake systemctl/runuser/loginctl
# (state in files). Run as root in a THROWAWAY container (creates
# accounts). CI: almalinux:10, debian:12.
# shellcheck disable=SC2016,SC2034
S=$(cd "$(dirname "$0")/.." && pwd)/switch-claude-user.sh
# Retired timers must not be in the UNITS default (#2585). Runs
# anywhere (no root needed), before the container guard.
R=$(cd "$(dirname "$0")/../.." && pwd)/continuous-work/retired-units.d
retired_in_units() { # $1 script, $2 retired-units.d dir
  sed -n '/^UNITS=/,/}$/p' "$1" | tr -c 'A-Za-z0-9_.@-' '\n' |
    grep '\.timer$' | while read -r u; do
      [ -e "$2/${u%.timer}" ] && echo "$u"; done
}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/r"; : > "$T/r/gone-unit"
sed 's/^UNITS=${UNITS:-"/&gone-unit.timer /' "$S" > "$T/fix.sh"
if [ -n "$(retired_in_units "$T/fix.sh" "$T/r")" ]; then
  echo "PASS  0a fixture with a retired timer is caught"
else echo "FAIL  0a fixture not caught"; rm -rf "$T"; exit 1; fi
bad=$(retired_in_units "$S" "$R"); rm -rf "$T"
if [ -n "$bad" ]; then
  echo "FAIL  0b retired timers in UNITS: $bad"; exit 1
fi
echo "PASS  0b no retired timer in UNITS default"
if [ "$(id -u)" != 0 ] || { [ ! -f /.dockerenv ] && [ ! -f /run/.containerenv ]; }; then
  echo "run as root in a container"; exit 2
fi
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
id boss >/dev/null 2>&1 || useradd -m -U -s /bin/sh boss
id claude >/dev/null 2>&1 || useradd -m -U -s /bin/sh claude
mkdir -p /home/claude/claude-setup
F=$(mktemp -d); trap 'rm -rf "$F"' EXIT; export ST="$F/st" LOGF="$F/log"; mkdir -p "$ST"
# fake systemctl: --user -M USER@ CMD [UNITS]; state = files ST/USER.{en,act}.UNIT
cat > "$F/systemctl" <<'E'
#!/bin/sh
shift; shift; u=${1%@}; shift; cmd=$1; shift
echo "$u $cmd $*" >> "$LOGF"
case $cmd in
  daemon-reload) exit 0 ;;
  disable) [ "$1" = --now ] && shift; for x; do rm -f "$ST/$u.en.$x" "$ST/$u.act.$x"; done ;;
  enable) [ "$1" = --now ] && shift
    for x; do [ "$u:$x" = "${FAIL_ON:-}" ] && exit 1; touch "$ST/$u.en.$x" "$ST/$u.act.$x"; done ;;
  start) exit 0 ;;
  is-active) [ -e "$ST/$u.act.$1" ] && echo active || { echo inactive; exit 3; } ;;
  is-enabled) [ -e "$ST/$u.en.$1" ] && echo enabled || { echo disabled; exit 1; } ;;
esac
E
printf '#!/bin/sh\necho "runuser $*" >> "$LOGF"\n' > "$F/runuser"
printf '#!/bin/sh\necho "loginctl $*" >> "$LOGF"\n' > "$F/loginctl"
chmod +x "$F/systemctl" "$F/runuser" "$F/loginctl"
export PATH="$F:$PATH" UNITS="a.timer b.path c.service"
for x in a.timer b.path c.service; do touch "$ST/boss.en.$x" "$ST/boss.act.$x"; done

out=$(sh "$S" to-claude boss 2>&1); rc=$?
check "1 to-claude: exit 0; all units on for claude, off for boss" '[ $rc -eq 0 ] && [ -e $ST/claude.act.c.service ] && [ -e $ST/claude.en.b.path ] && [ ! -e $ST/boss.en.a.timer ] && [ ! -e $ST/boss.act.c.service ]'
check "2 ends the admin tmux session, lingers claude, starts claude-work" 'grep -q "runuser -u boss -- tmux kill-session -t work" $LOGF && grep -q "loginctl enable-linger claude" $LOGF && grep -q "claude start claude-work.service" $LOGF'
check "3 admin units stopped BEFORE claude units start (port 8080)" '[ "$(grep -n "boss disable" $LOGF | head -1 | cut -d: -f1)" -lt "$(grep -n "claude enable" $LOGF | head -1 | cut -d: -f1)" ]'
out=$(sh "$S" back boss 2>&1); rc=$?
check "4 back: units on for boss again, off for claude" '[ $rc -eq 0 ] && [ -e $ST/boss.act.a.timer ] && [ ! -e $ST/claude.en.a.timer ]'
: > "$LOGF"
out=$(FAIL_ON=claude:b.path sh "$S" to-claude boss 2>&1); rc=$?
check "5 a unit fails for claude: exit 1, rolled back, boss runs everything" '[ $rc -eq 1 ] && echo "$out" | grep -q "rolled back" && echo "$out" | grep -q "b.path" && [ -e $ST/boss.act.a.timer ] && [ -e $ST/boss.act.b.path ] && [ ! -e $ST/claude.en.a.timer ]'
out=$(sh "$S" sideways boss 2>&1); rc=$?
check "6 bad mode: usage (exit 2)" '[ $rc -eq 2 ]'
mv /home/claude/claude-setup /home/claude/cs.x
out=$(sh "$S" to-claude boss 2>&1); rc=$?
check "7 files not copied yet: refused (exit 1), nothing switched" '[ $rc -eq 1 ] && echo "$out" | grep -q copy-claude-files && [ -e $ST/boss.act.a.timer ]'
mv /home/claude/cs.x /home/claude/claude-setup
echo "---"; echo "passed $pass, failed $fail"
rm -rf "$F"
[ "$fail" -eq 0 ]
