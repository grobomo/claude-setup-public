#!/usr/bin/env bash
# Tests for tools/lint-env-files (#1413).
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
L=$HERE/tools/lint-env-files
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/u"
printf '[Service]\nEnvironmentFile=-%%h/x.env\n' > "$T/u/a.service"
export ENV_LINT_HOME=$T
pass=0; fail=0
t() { # name, file content, want rc
  printf '%b' "$2" > "$T/x.env"
  out=$(python3 -I "$L" "$T/u"); rc=$?
  if [ "$rc" = "$3" ]; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1: rc $rc out: $out"; fail=$((fail+1)); fi
}
t inline-flagged 'A=1  # on (manager)\n' 1
t comment-line-ok '# A=1 # x\n; B=2\nC=3\n' 0
t quoted-hash-ok 'A="x # y"\nB='"'"'p # q'"'"'\nC=a#b\n' 0
t empty-ok 'A=\n\n' 0
t quote-then-comment 'A="x" # y\n' 1
t names-line "A=1 # c\n" 1
out=$(python3 -I "$L" "$T/u"); case $out in "$T/x.env:1: A has"*) echo "PASS  message"; pass=$((pass+1));; *) echo "FAIL  message: $out"; fail=$((fail+1));; esac
printf 'A=1\n' > "$T/x.env"
size=$(python3 -I "$L" "$T/u" | wc -c)
if [ "$size" = 0 ]; then echo "PASS  no-hits-empty-stdout"; pass=$((pass+1)); else echo "FAIL  no-hits stdout $size bytes"; fail=$((fail+1)); fi
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
