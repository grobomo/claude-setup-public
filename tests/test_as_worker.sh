#!/bin/bash
# Tests tools/as-worker with a fake sudo (no real user switch).
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
cat >"$T/sudo" <<'S'
#!/bin/sh
printf '%s\n' "$*" >"$FAKE_ARGS"
shift 4; "$@"
S
chmod +x "$T/sudo"
export AS_WORKER_SUDO=$T/sudo FAKE_ARGS=$T/args
export XDG_STATE_HOME=$T/st
A="$R/tools/as-worker"
"$A" claude3 262-a sh -c 'exit 4'; rc=$?
[ $rc = 4 ] && ok "AW1 exit code passed on" || no "AW1 rc=$rc"
grep -q '^-n -u claude3 -- sh -c exit 4$' "$T/args" &&
  ok "AW2 sudo -u claude3" || no "AW2 $(cat "$T/args")"
L3=$T/st/claude-setup/as-claude3.log
n=$(grep -c '262-a' "$L3" 2>/dev/null)
[ "$n" = 2 ] && ok "AW3 own log as-claude3.log" ||
  no "AW3 n=$n"
rm -f "$T/args"
for u in claude claude1 root claude10 'claude2 x'; do
  "$A" "$u" s id 2>/dev/null; rc=$?
  [ $rc = 2 ] && [ ! -e "$T/args" ] ||
    { no "AW4 user '$u' rc=$rc"; continue; }
done
[ ! -e "$T/args" ] && ok "AW4 bad USER refused, not run"
"$A" claude4 'bad step' id 2>/dev/null; rc=$?
[ $rc = 2 ] && [ ! -e "$T/args" ] &&
  ok "AW5 bad STEP refused" || no "AW5 rc=$rc"
"$A" claude4 s 2>/dev/null; rc=$?
[ $rc = 2 ] && ok "AW6 no command -> usage" || no "AW6 $rc"
# wrapper: as-claude2 -> as-worker claude2, old log name
unset AS_WORKER_SUDO
AS_CLAUDE2_SUDO=$T/sudo "$R/tools/as-claude2" w1 true
grep -q '^-n -u claude2 -- true$' "$T/args" &&
  [ -s "$T/st/claude-setup/as-claude2.log" ] &&
  ok "AW7 as-claude2 wrapper, as-claude2.log" ||
  no "AW7 $(cat "$T/args" 2>&1)"
if [ $fail = 0 ]; then echo "ALL PASS"; else
  echo "SOME FAILED"; exit 1; fi
