#!/bin/bash
# Tests for tools/check-process-evidence (#1247): the Process: line,
# Evidence headings, "not run", no record, and the digest.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
C=${C:-$D/tools/check-process-evidence}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
export ROUTE_OUT=$T/routes ROUTE_DB=$T/routes.db GH=$T/gh
export BOARD_CONFIG=$T/none.env
unset REPO
mkdir -p "$ROUTE_OUT"
rec() { # CARD VERSION
  printf 'deploy v%s abcd1234\n' "$2" >"$ROUTE_OUT/$1.process"
  cat >"$ROUTE_OUT/$1.process.md" <<'EOT'
# Process: deploy
## Steps
### Not evidence
## Evidence
### Live check
Each line.
### Verdict
Pass or fail.
## Done when
EOT
}
run() { "$C" "$@" >"$T/o" 2>"$T/e"; echo $? >"$T/rc"; }
rc() { [ "$(cat "$T/rc")" = "$1" ]; }
has() { grep -qx "$1" "$T/o"; }

good='Process: deploy v1 (abcd1234)

## Plan
x
### Live check
curl ok, exit 0
### verdict
Pass: PR 5'
rec 7 1
printf '%s\n' "$good" >"$T/b"; run --card 7 "$T/b"
t "E1 all there -> 0" 'rc 0 && has "evidence Live check: ok" && has "evidence Verdict: ok"'
t "E2 process line ok" 'grep -q "^process line: ok" "$T/o"'
t "E3 Steps headings not required" '! grep -q "Not evidence" "$T/o"'

printf '%s\n' "$good" | sed 's/v1/v2/' >"$T/b"; run --card 7 "$T/b"
t "E4 other version -> 1" 'rc 1 && grep -q "^process line: missing (want first line: Process: deploy v1 (abcd1234))" "$T/o"'

printf 'intro\n%s\n' "$good" >"$T/b"; run --card 7 "$T/b"
t "E5 not first line -> 1" 'rc 1'

printf '%s\n' "$good" | sed '/### Live check/,/curl/d' >"$T/b"; run --card 7 "$T/b"
t "E6 heading missing -> 1" 'rc 1 && has "evidence Live check: missing"'

printf '%s\n' "$good" | sed 's/^curl.*//' >"$T/b"; run --card 7 "$T/b"
t "E7 empty heading -> missing" 'rc 1 && has "evidence Live check: missing"'

printf '%s\n' "$good" | sed 's/^curl.*/Not run: no merge yet/' >"$T/b"; run --card 7 "$T/b"
t "E8 not run reported, not passed" 'rc 0 && has "evidence Live check: not run"'

run --card 8 "$T/b"
t "E9 no record -> 0, not checked" 'rc 0 && has "process: none recorded for #8, not checked"'

printf 'garbage\n' >"$ROUTE_OUT/9.process"; cp "$ROUTE_OUT/7.process.md" "$ROUTE_OUT/9.process.md"
run --card 9 "$T/b"
t "E10 bad record -> not checked" 'rc 0 && has "process: none recorded for #9, not checked"'

printf '%s\n' "$good" | run --card 7 -
t "E11 body on stdin" 'rc 0'
run --card x "$T/b"
t "E12 usage -> 4" 'rc 4'

# ---- digest ----
rm -f "$ROUTE_OUT/9.process"*
rec 11 1; rec 12 1
touch -d @1000 "$ROUTE_OUT/7.process"
touch -d @1000 "$ROUTE_OUT/11.process"
touch -d @1000 "$ROUTE_OUT/12.process"
cat >"$GH" <<'EOF'
#!/bin/bash
case "$3" in
  7) echo '{"closedAt":"1970-01-01T01:16:40Z"}' ;;
  11) echo '{"closedAt":"1970-01-01T03:16:40Z"}' ;;
  *) echo '{"closedAt":null}' ;;
esac
EOF
chmod +x "$GH"
python3 - "$ROUTE_DB" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("CREATE TABLE fixes(pr TEXT PRIMARY KEY, card INTEGER, n INTEGER,"
          " noted INTEGER, last INTEGER, head TEXT, kind TEXT)")
c.executemany("INSERT INTO fixes VALUES(?,?,?,0,0,'',?)",
              [("a", 7, 2, "fix"), ("b", 11, 1, None), ("c", 12, 3, "rebase")])
c.commit()
PY
run --digest
t "D1 digest line" 'rc 0 && has "process deploy: 2 done, median start to done 2.0h, send-backs 3"'
# D3: no REPO env -> REPO= from board.env, passed to gh as -R
printf 'PUBLIC_REPO=x/pub\nREPO="o/cards"\n' >"$T/board.env"
cat >"$GH" <<'EOF'
#!/bin/bash
echo "$*" >>"${GH_LOG:?}"
echo '{"closedAt":null}'
EOF
GH_LOG=$T/ghlog BOARD_CONFIG=$T/board.env run --digest
t "D3 board.env REPO -> gh -R" 'grep -q -- "-R o/cards$" "$T/ghlog" && ! grep -qv -- "-R o/cards$" "$T/ghlog"'
rm -f "$ROUTE_OUT"/*.process*; run --digest
t "D2 nothing recorded" 'rc 0 && has "process digest: no recorded process cards"'

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
