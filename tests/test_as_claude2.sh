#!/bin/bash
# Tests tools/as-claude2 with a fake sudo (no real user switch).
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
cat >"$T/sudo" <<'S'
#!/bin/sh
printf '%s\n' "$*" >"$FAKE_ARGS"; pwd >>"$FAKE_ARGS"
shift 4; "$@"
S
chmod +x "$T/sudo"
export AS_CLAUDE2_SUDO=$T/sudo AS_CLAUDE2_LOG=$T/log FAKE_ARGS=$T/args
A="$R/tools/as-claude2"
"$A" 107-a sh -c 'exit 3'; rc=$?
[ $rc = 3 ] && ok "AC1 exit code passed on" || no "AC1 rc=$rc"
grep -q '^-n -u claude2 -- sh -c exit 3$' "$T/args" &&
  ok "AC2 sudo -n -u claude2 --" || no "AC2 $(cat "$T/args")"
[ "$(sed -n 2p "$T/args")" = / ] && ok "AC3 runs from /" ||
  no "AC3 cwd"
s=$(awk -F'\t' '$2=="107-a"&&$3=="start"' "$T/log" | wc -l)
e=$(awk -F'\t' '$2=="107-a"&&$4=="rc=3"' "$T/log" | wc -l)
[ "$s$e" = 11 ] && ok "AC4 start+end logged" || no "AC4 $s$e"
grep -q "start	sh -c exit\\\\ 3" "$T/log" && ok "AC5 cmd quoted" ||
  no "AC5 $(cat "$T/log")"
n=$(wc -l <"$T/log")
"$A" 'bad step' id 2>/dev/null; rc=$?
[ $rc = 2 ] && [ "$(wc -l <"$T/log")" = "$n" ] &&
  ok "AC6 bad STEP refused, not run" || no "AC6 rc=$rc"
"$A" only-step 2>/dev/null; rc=$?
[ $rc = 2 ] && ok "AC7 no command -> usage" || no "AC7 rc=$rc"
rm -f "$T/args"
AS_CLAUDE2_LOG=/proc/nope/log "$A" x id 2>/dev/null; rc=$?
[ $rc = 2 ] && [ ! -e "$T/args" ] &&
  ok "AC8 unwritable log -> not run" || no "AC8 rc=$rc"
if [ $fail = 0 ]; then echo "ALL PASS"; else echo "SOME FAILED"; exit 1; fi
