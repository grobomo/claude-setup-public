#!/bin/bash
# Tests for tools/run-runner-tests (#2238): passes on the real
# directory, fails on a dir with a failing file or no files, and a
# mutant (failure ignored) is CAUGHT.
cd "$(dirname "$0")/.." || exit 1
fails=0
chk() { # label want_rc cmd...
  local l=$1 want=$2; shift 2
  out=$("$@" 2>&1); rc=$?
  echo "$l: rc=$rc"
  [ "$rc" = "$want" ] || { echo "$out" | tail -n 5; fails=$((fails + 1)); }
}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/good" "$T/bad" "$T/empty"
echo 'print("fine")' > "$T/good/test_a.py"
cp "$T/good/test_a.py" "$T/bad/test_a.py"
echo 'raise SystemExit(3)' > "$T/bad/test_b.py"
chk "real directory" 0 tools/run-runner-tests
chk "all files pass" 0 tools/run-runner-tests "$T/good"
chk "one file fails" 1 tools/run-runner-tests "$T/bad"
chk "no files" 1 tools/run-runner-tests "$T/empty"
out=$(tools/run-runner-tests "$T/bad")
case $out in *"FAIL: 1 of 2"*) ;; *) echo "bad summary: $out"; fails=$((fails + 1)) ;; esac
m=$(tools/run-mutation tools/run-runner-tests 'bad=$((bad + 1)); echo' 'echo' \
  -- bash -c 'tools/run-runner-tests "$1"; [ $? = 1 ]' x "$T/bad" 2>&1 | head -n 1)
echo "mutation failure ignored: $m"
case $m in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac
[ $fails = 0 ] && echo "ok: run-runner-tests" || echo "FAIL: $fails"
exit $((fails > 0))
