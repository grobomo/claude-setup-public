#!/bin/sh
# Tests login-github-with-token.sh with a fake gh (no network).
# shellcheck disable=SC2016,SC2034  # eval strings; rc read in eval
S=$(cd "$(dirname "$0")/.." && pwd)/login-github-with-token.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cat > "$T/gh" <<'G'
#!/bin/sh
echo "ARGS $*" >> "$LOG"
[ "$1 $2" = "auth login" ] && { IFS= read -r t; echo "TOK $t" >> "$LOG"; }
exit 0
G
chmod +x "$T/gh"; p=0; f=0
ok() { if eval "$2"; then p=$((p+1)); else f=$((f+1)); echo "FAIL $1"; fi; }
L=$T/log; : > "$L"
echo 'tok123' | LOG=$L GH=$T/gh sh "$S" > "$T/out" 2>&1; rc=$?
ok L1 '[ $rc -eq 0 ]'
ok L2 'grep -qx "TOK tok123" "$L"'
ok L3 'grep -qx "ARGS auth login --with-token" "$L"'
ok L4 'grep -qx "ARGS auth setup-git" "$L"'
ok L5 'grep -qx "ARGS auth status" "$L"'
ok L6 '! grep -q tok123 "$T/out"'
: > "$L"
echo '' | LOG=$L GH=$T/gh sh "$S" > "$T/out" 2>&1; rc=$?
ok E1 '[ $rc -eq 1 ] && [ ! -s "$L" ]'
LOG=$L GH=$T/nope sh "$S" < /dev/null > /dev/null 2>&1; rc=$?
ok E2 '[ $rc -eq 2 ]'
echo "passed $p, failed $f"; [ $f -eq 0 ]
