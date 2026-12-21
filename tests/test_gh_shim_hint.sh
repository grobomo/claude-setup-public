#!/usr/bin/env bash
# Tests #1473: the gh shim drops the "gh event listen" hint block from stderr
# and passes all other stderr through unchanged (limit path, split chunks,
# final flush). Usage: bash tests/test_gh_shim_hint.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export GH_LIMIT_DIR=$T/state
unset GH GH_REAL GH_SHIM_SKIP GH_SHIM_ACTIVE GH_SHIM_NO_FILTER
mkdir -p "$T/shim" "$T/real"
cp "$ROOT/tools/gh-shim/gh" "$T/shim/gh"
cp "$ROOT/tools/gh_limit.py" "$ROOT/tools/atomic_write.py" "$T/"
# fake gh: stdout "OPEN"; stderr from $FAKE_ERR (printf format), slow chunks
cat > "$T/real/gh" <<'EOS'
#!/bin/sh
echo OPEN
printf "$FAKE_ERR" >&2
[ -n "${FAKE_SPLIT:-}" ] && sleep 0.2 && printf "$FAKE_ERR2" >&2
exit "${FAKE_RC:-0}"
EOS
chmod +x "$T/real/gh"
P=$T/shim:$T/real:/usr/bin:/bin
fail=0
HINT='hint: watch checks with\n  gh event listen --repo x\nhint: done\n'
chk() {  # name expected-stderr
  if [ "$got" = "$2" ]; then echo "PASS  $1"; else echo "FAIL  $1 got=[$got]"; fail=1; fi
}
run() { PATH=$P timeout 10 gh pr view 1 2>"$T/err" >/dev/null; cat "$T/err"; }
# T1 limit path (limit on, SKIP unset): hint dropped, other lines kept
got=$(FAKE_ERR="warn one\n${HINT}warn two\n" run); chk "T1 limit path drops hint" "$(printf 'warn one\nwarn two')"
# T2 SKIP path (inside gh_limit.run) also filtered
got=$(GH_SHIM_SKIP=1 FAKE_ERR="${HINT}tail\n" run); chk "T2 skip path drops hint" "tail"
# T3 hint split across read chunks
got=$(FAKE_SPLIT=1 FAKE_ERR='hint: watch\n  gh ev' FAKE_ERR2='ent listen now\nafter\n' run); chk "T3 split chunks" "after"
# T4 hint at EOF without trailing newline is flushed/dropped; other text kept
got=$(FAKE_ERR='keep\nhint: x\n  gh event listen' run); chk "T4 final flush drops hint" "keep"
got=$(FAKE_ERR='keep\nhint: other advice\n  more' run); chk "T5 non-event hint kept at EOF" "$(printf 'keep\nhint: other advice\n  more')"
# T6 failing gh: rc kept, text kept
FAKE_RC=3 FAKE_ERR='boom\n' PATH=$P gh x 2>"$T/err" >/dev/null; rc=$?; out=$(cat "$T/err")
[ "$out" = boom ] && [ $rc = 3 ] && echo "PASS  T6 rc and stderr kept" || { echo "FAIL  T6 rc=$rc out=$out"; fail=1; }
# T7 stdout untouched; GH_SHIM_NO_FILTER keeps the hint
out=$(PATH=$P FAKE_ERR="$HINT" gh pr view 1 2>/dev/null)
[ "$out" = OPEN ] && echo "PASS  T7 stdout intact" || { echo "FAIL  T7 $out"; fail=1; }
got=$(GH_SHIM_NO_FILTER=1 FAKE_ERR="$HINT" run | head -c 5); chk "T8 filter off keeps hint" "hint:"
# T9 the card's check: 2>&1 prints only the value
out=$(PATH=$P FAKE_ERR="$HINT" gh pr view 1 --json state 2>&1)
[ "$out" = OPEN ] && echo "PASS  T9 2>&1 prints only OPEN" || { echo "FAIL  T9 [$out]"; fail=1; }
exit $fail
