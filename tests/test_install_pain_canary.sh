#!/usr/bin/env bash
# Tests install-pain-canary.sh under
# ROOT=temp dir (#3213, part of #1728).
set -u
cd "$(dirname "$0")/.." || exit 1
S=${1:-modules/pain/install-pain-canary.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
bad() { echo "FAIL: $1"; fail=1; }
# Shims log each external command's
# argv, then run the real one.
B=$T/bin; mkdir -p "$B"
L=$T/argv.log
for c in openssl tr wc rm chmod chown \
  mv mkdir date sed cat id dirname; do
  r=$(command -v "$c") || continue
  printf '#!/bin/sh\necho "%s $*" >>"%s"\nexec "%s" "$@"\n' \
    "$c" "$L" "$r" >"$B/$c"
  chmod +x "$B/$c"
done
R=$T/root; mkdir -p "$R/home/alice"
run() { ROOT=$R PATH=$B:$PATH sh "$S" "$@"; }
O=$T/out
run plant alice >"$O" 2>&1 ||
  bad "first run exit $?"
TK=$R/etc/credstore/pain-scorer-canary
DE=$R/home/alice/.pain-score.json
RU=$R/etc/audit/rules.d/50-pain-canary.rules
m() { stat -c %a "$1" 2>/dev/null; }
[ "$(m "$TK")" = 600 ] || bad "token mode $(m "$TK")"
[ "$(m "$DE")" = 644 ] || bad "decoy mode $(m "$DE")"
[ "$(m "$RU")" = 640 ] || bad "rules mode $(m "$RU")"
grep -q '^chown' "$L" && bad "chown ran under ROOT"
grep -q 'owner step skipped' "$O" ||
  bad "no owner-skipped line"
tok=$(cat "$TK" 2>/dev/null)
[ "${#tok}" = 48 ] || bad "token length ${#tok}"
case $tok in *[!0-9a-f]*|'') bad "token not hex";; esac
if [ -n "$tok" ]; then
  grep -qF "$tok" "$O" && bad "token in output"
  grep -qF "$tok" "$L" && bad "token in argv"
fi
python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
assert d["chain_head"]==sys.argv[2]
assert d["updated"].endswith("Z")' \
  "$DE" "$tok" 2>/dev/null ||
  bad "decoy JSON or chain_head"
grep -q MAINUSER "$RU" && bad "MAINUSER left"
n=$(grep -c 'path=/home/alice/.pain-score.json' "$RU")
[ "$n" = 2 ] || bad "rule lines for alice $n"
# Re-run keeps the token.
run plant alice >"$O" 2>&1 || bad "re-run exit"
[ "$(cat "$TK")" = "$tok" ] || bad "re-run changed token"
grep -q 'token: kept' "$O" || bad "no kept line"
# Short token is replaced.
printf 'abc' >"$TK"
run plant alice >"$O" 2>&1 || bad "short re-run exit"
t2=$(cat "$TK"); [ "${#t2}" = 48 ] || bad "short not replaced"
# Symlink target refused, nothing written.
R2=$T/r2; mkdir -p "$R2/home/bob" "$R2/etc/credstore"
ln -s "$T/evil" "$R2/etc/credstore/pain-scorer-canary"
ROOT=$R2 sh "$S" plant bob >"$O" 2>&1 &&
  bad "symlink accepted"
grep -q 'refused:.*symlink' "$O" || bad "no refused line"
[ -e "$T/evil" ] && bad "wrote through symlink"
[ -e "$R2/home/bob/.pain-score.json" ] && bad "decoy after refuse"
# Bad user name and no ROOT refused.
ROOT=$R sh "$S" plant '../x' >/dev/null 2>&1 && bad "bad user ok"
if [ "$(id -u)" != 0 ]; then
  sh "$S" plant alice >/dev/null 2>&1 && bad "no ROOT ok"
fi
[ "$fail" = 0 ] && echo "PASS: $S"
exit "$fail"
