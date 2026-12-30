#!/bin/bash
# Fails when a change adds or edits a line in the frozen
# wiki/queue/allowlist.txt (decision 0176, card #4188).
# Removals pass. New paths go in wiki/queue/allowlist.d/CARD.txt.
# REPO=dir tests another repo (used by the self-test below).
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
F=wiki/queue/allowlist.txt
check() { # $1 = repo dir; 0 ok/skip, 1 frozen file grew
  local r=$1 mb n
  git -C "$r" rev-parse -q --verify origin/main >/dev/null || {
    echo "skip: no origin/main"; return 0; }
  mb=$(git -C "$r" merge-base origin/main HEAD) || return 0
  # numstat col 1 = added lines, incl. blank and '+...' lines
  n=$(git -C "$r" diff --numstat "$mb" -- "$F" | cut -f1)
  [ "${n:-0}" = 0 ] && return 0
  echo "FAIL $F is frozen (decision 0176): $n line(s) added or changed."
  echo "Put new root paths in wiki/queue/allowlist.d/CARD.txt."
  return 1
}
if [ -n "${REPO:-}" ]; then check "$REPO"; exit $?; fi

fail=0
no() { echo "FAIL $1"; fail=1; }
check "$D" || fail=1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
g() { git -C "$T" -c user.name=t -c user.email=t@x "$@"; }
mkdir -p "$T/wiki/queue/allowlist.d"
git init -q -b main "$T"
printf 'a\nb\n' >"$T/$F"
g add -A; g commit -qm base; g update-ref refs/remotes/origin/main HEAD
check "$T" >/dev/null || no "unchanged file passes"
printf 'a\nb\nc\n' >"$T/$F"
out=$(check "$T"); rc=$?
[ $rc -eq 1 ] || no "appended line must fail"
case $out in *0176*allowlist.d/CARD.txt*) ;; *) no "message names allowlist.d and 0176";; esac
printf 'a\nb\n\n' >"$T/$F"
check "$T" >/dev/null && no "appended blank line must fail"
printf 'a\nb\n++c\n' >"$T/$F"
check "$T" >/dev/null && no "appended '+' line must fail"
printf 'a\nX\n' >"$T/$F"
check "$T" >/dev/null && no "changed line must fail"
printf 'a\n' >"$T/$F"
check "$T" >/dev/null || no "removed line passes"
g checkout -q -- "$F"; echo n >"$T/wiki/queue/allowlist.d/9.txt"
check "$T" >/dev/null || no "line in allowlist.d passes"
rm -rf "$T/.git"; git init -q "$T"
check "$T" | grep -q '^skip' || no "no origin/main skips"
[ $fail -eq 0 ] && echo "ok test_allowlist_frozen"
exit $fail
