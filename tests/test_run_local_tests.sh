#!/bin/bash
# Tests for tools/run-local-tests (#287): path -> test mapping, exit codes.; H1 C1 S1 are read in check evals
# shellcheck disable=SC2016,SC2034  # check strings are single-quoted on purpose: check() evals them
set -u
# a git hook (pre-push) exports GIT_DIR; without this unset the repos below
# would be the real one (#1287)
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)
# CI sets JOBS=4; older tests assume serial (#1565)
unset RUN_LOCAL_TESTS_JOBS
D=$(cd "$(dirname "$0")/.." && pwd)
D0=$D
RT=${RT:-$D/tools/run-local-tests}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
check() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
export LOCAL_TESTS_CONF=$T/conf
# lock-wait lines (#2007) go to a temp file, never the real cache (#3797)
export RUN_LOCAL_TESTS_WAIT_LOG=$T/waits
export XDG_CACHE_HOME=$T/cache; mkdir -p "$XDG_CACHE_HOME"
printf 'a/\ttrue\nb/\tfalse\nc/\techo C\n# note\nc/x\techo C\n' > "$T/conf"
# shellcheck disable=SC2034  # rc is read inside check (eval)
r() { "$RT" "$@" >"$T/o" 2>&1; rc=$?; }

r a/f; check "T1 match, passing test: exit 0" '[ $rc = 0 ] && grep -q "^ok   true" "$T/o"'
r b/f; check "T2 failing test: exit 1, FAIL line" '[ $rc = 1 ] && grep -q "^FAIL false" "$T/o"'
r z/f; check "T3 no match: exit 0, nothing run" '[ $rc = 0 ] && [ ! -s "$T/o" ]'
r --list a/f b/f; check "T4 --list prints, runs nothing" '[ $rc = 0 ] && [ "$(cat "$T/o")" = "$(printf "true\nfalse")" ]'
r c/x c/y; check "T5 same command twice runs once" '[ "$(grep -c "^ok   echo C" "$T/o")" = 1 ]'
r --bogus; check "T6 unknown flag: exit 2" '[ $rc = 2 ]'
LOCAL_TESTS_CONF=$T/none r a/f; check "T7 missing conf: exit 2" '[ $rc = 2 ]'
# T8: no args uses git diff vs BASE in a throwaway repo
G=$T/g; mkdir -p "$G/tools" "$G/a"; cp "$RT" "$G/tools/run-local-tests"
git -C "$G" init -q -b main; git -C "$G" -c user.name=t -c user.email=t@e commit -q --allow-empty -m i
git -C "$G" checkout -q -b w; echo x > "$G/a/f"; git -C "$G" add a/f
RT=$G/tools/run-local-tests BASE=main r
check "T8 no args: staged change in a/ runs its test" '[ $rc = 0 ] && grep -q "^ok   true" "$T/o"'
# T9-T11: the default is the directory tools/local-tests.d/*.conf
# (sorted), plus the old tools/local-tests.conf if it still exists (#489).
mkdir -p "$G/tools/local-tests.d"
printf 'a/\techo B\n' > "$G/tools/local-tests.d/b.conf"
printf 'a/\techo A\n' > "$G/tools/local-tests.d/a.conf"
printf 'a/\techo X\n' > "$G/tools/local-tests.d/notes.txt"
export -n LOCAL_TESTS_CONF; unset LOCAL_TESTS_CONF
RT=$G/tools/run-local-tests; r --list a/f
check "T9 dir: every *.conf, sorted, other files ignored" '[ "$(cat "$T/o")" = "$(printf "echo A\necho B")" ]'
printf 'a/\techo OLD\n' > "$G/tools/local-tests.conf"
r --list a/f
check "T10 old conf still read, after the dir" '[ "$(cat "$T/o")" = "$(printf "echo A\necho B\necho OLD")" ]'
rm -rf "$G/tools/local-tests.d" "$G/tools/local-tests.conf"
r --list a/f
check "T11 no conf at all: exit 2" '[ $rc = 2 ]'
# T12-T14 (#565): a failure always names the suite and why
printf 'a/\tprintf "\\377\\376bad\\n"; exit 3\nb/\tkill -9 $$\n' > "$T/conf2"
LOCAL_TESTS_CONF=$T/conf2 r a/f
check "T12 non-UTF-8 output: FAIL line, exit 1, no traceback" '[ $rc = 1 ] && grep -q "^FAIL printf" "$T/o" && grep -q "^       exit 3" "$T/o" && ! grep -q Traceback "$T/o"'
LOCAL_TESTS_CONF=$T/conf2 r b/f
check "T13 killed suite: FAIL line names it" '[ $rc = 1 ] && grep -q "^FAIL kill" "$T/o" && grep -q "^       exit -9" "$T/o"'
printf 'a/\techo boom >&2; exit 4\n' > "$T/conf3"
LOCAL_TESTS_CONF=$T/conf3 r a/f
check "T14 no marker line: output tail shown" '[ $rc = 1 ] && grep -q "^FAIL echo boom" "$T/o" && grep -q "  boom" "$T/o"'
# T15 (#610): a test that reads stdin gets EOF, never hangs
printf 'a/\tcat >/dev/null\n' > "$T/conf4"
# rc is read inside the check string (eval), which shellcheck cannot see
# shellcheck disable=SC2034
r_open() { timeout 10 "$RT" "$@" >"$T/o" 2>&1 < <(sleep 30); rc=$?; }  # stdin held open
LOCAL_TESTS_CONF=$T/conf4 r_open a/f
check "T15 suite reading stdin finishes (stdin is /dev/null)" '[ $rc = 0 ] && grep -q "^ok   cat" "$T/o"'
# T16-T18 (#622): runs niced; one runner at a time; a stuck lock times out
export RUN_LOCAL_TESTS_LOCK=$T/lock
unset RUN_LOCAL_TESTS_HELD RUN_LOCAL_TESTS_WAIT RUN_LOCAL_TESTS_NICE  # CI sets WAIT=0 (#764); #777: NICE=0 too
printf 'a/\tps -o ni= -p $$ > %s/ni\n' "$T" > "$T/conf5"
LOCAL_TESTS_CONF=$T/conf5 RUN_LOCAL_TESTS_NICE=7 r a/f
check "T16 suite runs at the set nice value (added to ours, max 19)" '[ "$(tr -d " " < "$T/ni")" = $(( $(nice) + 7 > 19 ? 19 : $(nice) + 7 )) ]'
LOCAL_TESTS_CONF=$T/conf5 r a/f
check "T16b default adds nice 10" '[ "$(tr -d " " < "$T/ni")" = $(( $(nice) + 10 > 19 ? 19 : $(nice) + 10 )) ]'
printf 'a/\tsleep 3; echo first >> %s/order\n' "$T" > "$T/conf6"
printf 'b/\techo second >> %s/order\n' "$T" > "$T/conf7"
rm -f "$T/order"
LOCAL_TESTS_CONF=$T/conf6 "$RT" a/f >/dev/null 2>&1 & sleep 0.5
LOCAL_TESTS_CONF=$T/conf7 "$RT" b/f >/dev/null 2>&1; wait
check "T17 second runner waits for the first" '[ "$(paste -sd, "$T/order")" = first,second ]'
exec 9>"$T/lock"; flock -n 9
S=$(date +%s); LOCAL_TESTS_CONF=$T/conf7 RUN_LOCAL_TESTS_WAIT=2 r b/f; D=$(( $(date +%s) - S ))
check "T18 stuck lock: waits the limit, then runs anyway" '[ $rc = 0 ] && [ $D -ge 2 ] && [ $D -lt 10 ]'
check "T18b the gave-up wait is logged to the temp wait log" 'grep -q "gave-up" "$T/waits"'
check "T18c no run-local-tests-waits file in XDG_CACHE_HOME" '[ ! -e "$XDG_CACHE_HOME/run-local-tests-waits" ]'
exec 9>&-
# T19: nested under a runner that holds the lock: no wait
exec 9>"$T/lock"; flock -n 9
S=$(date +%s); RUN_LOCAL_TESTS_HELD=1 LOCAL_TESTS_CONF=$T/conf7 RUN_LOCAL_TESTS_WAIT=20 r b/f; D=$(( $(date +%s) - S ))
check "T19 nested runner (HELD set) does not wait for the lock" '[ $rc = 0 ] && [ $D -lt 5 ]'
exec 9>&-
# T20-T26 (#772): changed shell files go through shellcheck (a fake
# one here: it reports SC1007 for every line holding "REPO= ", and
# an info note SC2016 for "NOTE" lines unless given -S warning).
unset RUN_LOCAL_TESTS_SHELLCHECK
mkdir -p "$T/bin" "$T/nosc" "$G/a"
cat > "$T/bin/shellcheck" <<'SC'
#!/bin/bash
echo "$*" >> "${SC_LOG:?}"
rc=0 warn=n
case " $* " in *" -S warning "*) warn=y ;; esac
for f in "$@"; do
  case $f in -*|warning) continue ;; esac
  n=$(grep -n 'REPO= ' "$f" | cut -d: -f1)
  for l in $n; do echo "$f:$l:6: warning: Remove space after = [SC1007]"; rc=1; done
  [ $warn = y ] && continue
  n=$(grep -n 'NOTE' "$f" | cut -d: -f1)
  for l in $n; do echo "$f:$l:6: note: Expressions don't expand in single quotes [SC2016]"; rc=1; done
done
exit $rc
SC
chmod +x "$T/bin/shellcheck"
ln -s "$(command -v python3)" "$T/nosc/python3"
export SC_LOG=$T/sc.log
printf '#!/bin/sh\nREPO= true\n' > "$G/a/bad.sh"
printf '#!/bin/sh\ntrue\n' > "$G/a/good.sh"
printf '#!/usr/bin/env bash\nREPO= true\n' > "$G/a/tool"
printf '# REPO= x\n' > "$G/a/x.py"
printf 'REPO= x\n' > "$G/a/notes"
printf '#!/bin/sh\necho NOTE\n' > "$G/a/note.sh"
RT=$G/tools/run-local-tests
sc() { : > "$SC_LOG"; PATH=$T/bin:$PATH LOCAL_TESTS_CONF=$T/conf r "$@"; }
sc a/bad.sh
check "T20 .sh with a finding: FAIL line, exit 1" '[ $rc = 1 ] && grep -q "^FAIL shellcheck: a/bad.sh:2:6: .*SC1007" "$T/o"'
sc a/good.sh
check "T21 clean .sh: ok line, exit 0" '[ $rc = 0 ] && grep -q "^ok   shellcheck 1 file" "$T/o"'
: > "$SC_LOG"; PATH=$T/nosc LOCAL_TESTS_CONF=$T/conf r a/bad.sh
check "T22 shellcheck missing: skip line, exit 0" '[ $rc = 0 ] && [ "$(grep -c "^skip shellcheck: not installed" "$T/o")" = 1 ]'
sc a/tool
check "T23 shebang file, no extension: checked" '[ $rc = 1 ] && grep -q "^FAIL shellcheck: a/tool:2" "$T/o"'
sc a/x.py a/notes a/gone.sh
check "T24 .py, no-shebang file, deleted .sh: not checked" '[ $rc = 0 ] && [ ! -s "$SC_LOG" ] && ! grep -q shellcheck "$T/o"'
: > "$SC_LOG"; RUN_LOCAL_TESTS_SHELLCHECK=0 PATH=$T/bin:$PATH LOCAL_TESTS_CONF=$T/conf r a/bad.sh
check "T25 RUN_LOCAL_TESTS_SHELLCHECK=0: off" '[ $rc = 0 ] && [ ! -s "$SC_LOG" ]'
sc a/bad.sh a/good.sh a/tool
check "T26 one call per file, flags -f gcc -S warning, 2 findings" '[ $rc = 1 ] && [ "$(cat "$SC_LOG")" = "$(printf -- "-f gcc -S warning -- a/bad.sh\n-f gcc -S warning -- a/good.sh\n-f gcc -S warning -- a/tool")" ] && [ "$(grep -c "^FAIL shellcheck" "$T/o")" = 2 ]'
sc a/note.sh
check "T27 note-level finding only: ok, exit 0 (#773)" '[ $rc = 0 ] && grep -q "^ok   shellcheck 1 file" "$T/o"'
# T28: the same with the real shellcheck, if installed (SC2016 is
# a note; the full lint tools/shellcheck-all-shell-files passes it).
if command -v shellcheck >/dev/null; then
  printf '#!/bin/sh\necho '"'"'$HOME'"'"'\n' > "$G/a/real.sh"
  : > "$SC_LOG"; LOCAL_TESTS_CONF=$T/conf r a/real.sh
  check "T28 real shellcheck: SC2016 note passes (#773)" '[ $rc = 0 ] && grep -q "^ok   shellcheck 1 file" "$T/o"'
else
  echo "skip T28: shellcheck not installed"
fi
# T29-T31 (#776): each suite runs under a fresh temp HOME
printf 'h/\tprintf "%%s %%s %%s\\n" "$HOME" "$XDG_CONFIG_HOME" "$XDG_STATE_HOME" > %s/h1; test -z "$(ls -A $HOME)"\n' "$T" > "$T/confh"
printf 'h/\tprintf "%%s\\n" "$HOME" > %s/h2\n' "$T" >> "$T/confh"
LOCAL_TESTS_CONF=$T/confh r h/f
read -r H1 C1 S1 < "$T/h1"; H2=$(cat "$T/h2")
check "T29 HOME and XDG dirs are in a temp dir, not the real HOME" '[ $rc = 0 ] && [ "$H1" != "$HOME" ] && [ "$C1" = "$H1/.config" ] && [ "$S1" = "$H1/.local/state" ]'
check "T30 empty at start, and each suite gets its own HOME" '[ "$H1" != "$H2" ]'
check "T31 temp HOME is deleted after the suite" '[ ! -e "$H1" ]'
RUN_LOCAL_TESTS_REAL_HOME=1 LOCAL_TESTS_CONF=$T/confh r h/f
check "T32 RUN_LOCAL_TESTS_REAL_HOME=1 keeps the real HOME" '[ "$(cut -d" " -f1 "$T/h1")" = "$HOME" ]'
# T33-T36 (#806): a hung suite ends at the limit, children too
printf 'a/\tsleep 300 & echo $! > %s/kid; wait\n' "$T" > "$T/conft"
S=$(date +%s); RUN_LOCAL_TESTS_SUITE_TIMEOUT=2 LOCAL_TESTS_CONF=$T/conft r a/f; D=$(( $(date +%s) - S ))
check "T33 hung suite: FAIL timeout line, exit 1, ends at the limit" '[ $rc = 1 ] && grep -q "^FAIL timeout: sleep 300" "$T/o" && [ $D -ge 2 ] && [ $D -lt 20 ]'
# A killed child can linger a moment (dying, or an unreaped zombie)
# on a busy host: wait up to 5 s before calling it alive (#4132).
K=$(cat "$T/kid"); i=0
while kill -0 "$K" 2>/dev/null && [ $i -lt 50 ]; do
  sleep 0.1; i=$((i+1)); done
check "T34 the suite's child process was killed too" '! kill -0 "$K" 2>/dev/null'
RUN_LOCAL_TESTS_SUITE_TIMEOUT=5 LOCAL_TESTS_CONF=$T/conf7 r b/f
check "T35 a quick suite is unaffected by the limit" '[ $rc = 0 ] && grep -q "^ok   echo second" "$T/o"'
# T36-T38: the full lint skips itself outside CI (the real conf)
F=$D0/tools/local-tests.d/shellcheck-all-773.conf
mkdir -p "$T/fl/tools"; printf '#!/bin/sh\necho RAN-FULL-LINT\n' > "$T/fl/tools/shellcheck-all-shell-files"
chmod +x "$T/fl/tools/shellcheck-all-shell-files"
grep -P '^\t' "$F" | head -1 | cut -f2- > "$T/fl/cmd"
fl() { (cd "$T/fl" && env -u CI "$@" sh -c "$(cat cmd)" >"$T/o" 2>&1); rc=$?; }
fl env; check "T36 no CI: one skip line, lint not run" '[ $rc = 0 ] && grep -q "^skip full shellcheck" "$T/o" && ! grep -q RAN-FULL "$T/o"'
fl env CI=1; check "T37 CI set: lint runs" '[ $rc = 0 ] && grep -q RAN-FULL "$T/o"'
fl env RUN_LOCAL_TESTS_FULL_LINT=1; check "T38 FULL_LINT=1: lint runs" '[ $rc = 0 ] && grep -q RAN-FULL "$T/o"'
printf 'a/\techo "skip demo reason"\n' > "$T/confs"
LOCAL_TESTS_CONF=$T/confs r a/f
check "T39 a passing suite's skip line is shown" '[ $rc = 0 ] && grep -q "^       skip demo reason" "$T/o"'
# T40: a runner error (NUL byte in the command: Popen raises) prints a
# FAIL line, not an UnboundLocalError crash
printf 'b/\techo a\0b\n' > "$T/confn"
LOCAL_TESTS_CONF=$T/confn r b/f
check "T40 runner error: FAIL line, exit 1, no crash" '[ $rc = 1 ] && grep -q "^FAIL echo" "$T/o" && grep -q "runner error: ValueError" "$T/o" && ! grep -q "crashed\|Unbound" "$T/o"'
# T41-T44 (#887): per-file time and memory limit. Fakes: one sleeps,
# one allocates 200 MB (as real shellcheck, it says "out of memory"
# and exits 251 when the cap stops it).
mkdir -p "$T/lim"
printf '#!/bin/bash\nsleep 30\n' > "$T/lim/shellcheck"
chmod +x "$T/lim/shellcheck"
printf '#!/bin/sh\ntrue\n' > "$G/a/ok2.sh"
t0=$SECONDS
PATH=$T/lim:$PATH RUN_LOCAL_TESTS_SHELLCHECK_TIMEOUT=1 LOCAL_TESTS_CONF=$T/conf r a/good.sh
check "T41 slow shellcheck: killed, FAIL over s, exit 1, fast" '[ $rc = 1 ] && grep -q "^FAIL shellcheck: a/good.sh over 1 s" "$T/o" && [ $((SECONDS-t0)) -lt 15 ]'
cat > "$T/lim/shellcheck" <<'SC'
#!/bin/bash
python3 -c 'x = bytearray(200 << 20)' 2>/dev/null || { echo "shellcheck: out of memory"; exit 251; }
exit 0
SC
PATH=$T/lim:$PATH RUN_LOCAL_TESTS_SHELLCHECK_MEM_MB=150 LOCAL_TESTS_CONF=$T/conf r a/good.sh
check "T42 memory over the cap: FAIL over 150 MB, exit 1" '[ $rc = 1 ] && grep -q "^FAIL shellcheck: a/good.sh over 150 MB" "$T/o"'
PATH=$T/lim:$PATH RUN_LOCAL_TESTS_SHELLCHECK_MEM_MB=0 LOCAL_TESTS_CONF=$T/conf r a/good.sh
check "T43 MEM_MB=0: no cap, the allocation works" '[ $rc = 0 ] && grep -q "^ok   shellcheck 1 file" "$T/o"'
sc a/bad.sh a/ok2.sh
check "T44 finding stays FAIL, other file still checked" '[ $rc = 1 ] && grep -q "^FAIL shellcheck: a/bad.sh:2" "$T/o" && [ "$(wc -l < "$SC_LOG")" = 2 ]'
# T45-T47 (#1097): a suite that leaves a temp item in its TMPDIR FAILs
printf 'l/\tmktemp -d\nm/\tmkdir "$(mktemp -d)/x"; rm -rf "$TMPDIR"/*\nn/\ttest -n "$TMPDIR"\n' > "$T/confl"
LOCAL_TESTS_CONF=$T/confl RUN_LOCAL_TESTS_SHELLCHECK=0 r l/f
check "T45 leaked mktemp dir: FAIL naming it, exit 1" '[ $rc = 1 ] && grep -q "^FAIL mktemp -d" "$T/o" && grep -q "FAIL leaked 1 temp item(s): tmp\." "$T/o"'
LOCAL_TESTS_CONF=$T/confl RUN_LOCAL_TESTS_SHELLCHECK=0 r m/f
check "T46 suite that cleans up: ok" '[ $rc = 0 ] && grep -q "^ok   mkdir" "$T/o"'
LOCAL_TESTS_CONF=$T/confl RUN_LOCAL_TESTS_SHELLCHECK=0 RUN_LOCAL_TESTS_LEAK_CHECK=0 r l/f
check "T47 LEAK_CHECK=0 turns the check off" '[ $rc = 0 ]'
# T48-T49 (#1310): suites get no GIT_DIR etc.; a scratch repo is untouched
S=$T/scratch; git init -q -b main "$S"; git -C "$S" config user.name t
before=$(find "$S" -type f -not -path '*/hooks/*' | sort | xargs cat | md5sum)
printf 'g/\tcd "$TMPDIR" && git init -q -b main w && git -C w -c user.name=t -c user.email=t@e commit -q --allow-empty -m x && rm -rf w\nh/\ttest -z "${GIT_DIR-}${GIT_WORK_TREE-}${GIT_INDEX_FILE-}"\n' > "$T/confg"
GIT_DIR=$S/.git GIT_WORK_TREE=$S GIT_INDEX_FILE=$S/.git/index LOCAL_TESTS_CONF=$T/confg RUN_LOCAL_TESTS_SHELLCHECK=0 r g/f h/f
after=$(find "$S" -type f -not -path '*/hooks/*' | sort | xargs cat | md5sum)
check "T48 suite sees no git env vars" '[ $rc = 0 ] && grep -q "^ok   test -z" "$T/o"'
check "T49 scratch repo refs and config unchanged" '[ "$before" = "$after" ] && [ -z "$(git -C "$S" branch --list)" ]'
# T50-T52 (#1565): RUN_LOCAL_TESTS_JOBS runs suites at once; default serial
printf 's/\tsleep 2; echo one\ns/\tsleep 2; echo two\ns/\tfalse\n' > "$T/confp"
t0=$SECONDS
LOCAL_TESTS_CONF=$T/confp RUN_LOCAL_TESTS_SHELLCHECK=0 RUN_LOCAL_TESTS_JOBS=3 r s/f
d3=$((SECONDS-t0))
check "T50 JOBS=3: 2 sleepy suites overlap (under 4 s)" '[ "$d3" -lt 4 ]'
check "T51 JOBS=3: every suite reported, failure kept, exit 1" '[ $rc = 1 ] && grep -q "^ok   sleep 2; echo one" "$T/o" && grep -q "^ok   sleep 2; echo two" "$T/o" && grep -q "^FAIL false" "$T/o"'
t0=$SECONDS
LOCAL_TESTS_CONF=$T/confp RUN_LOCAL_TESTS_SHELLCHECK=0 RUN_LOCAL_TESTS_JOBS='' r s/f
d1=$((SECONDS-t0))
check "T52 default is serial (4 s or more)" '[ "$d1" -ge 4 ]'
# T53-T54 (#1666): a prefix naming an existing file matches only that file
unset LOCAL_TESTS_CONF
RT=$D0/tools/run-local-tests; r --list tools/claim_gate.py
check "T53 tools/claim_gate.py does not select the lock test" '! grep -q test_lock.sh "$T/o"'
r --list tools/cl
check "T54 tools/cl still selects the lock test" 'grep -q test_lock.sh "$T/o"'
# T55-T57 (#1999): a suite that raises real pain fails loud
printf 'p/\t$PAIN_CMD --kind x\n' > "$T/confpain"
LOCAL_TESTS_CONF=$T/confpain r p/f
check "T55 default PAIN_CMD: suite FAILs (message shown)" '[ $rc = 1 ] && grep -q "real pain call" "$T/o"'
printf 'p/\tPAIN_CMD=/bin/true; $PAIN_CMD --kind x\n' > "$T/confpain"
LOCAL_TESTS_CONF=$T/confpain r p/f
check "T56 suite with its own PAIN_CMD fake passes" '[ $rc = 0 ]'
printf 'p/\tPAIN_CMD=/bin/true; $PAIN_CMD\n' > "$T/confpain"
PAIN_CMD=/bin/true LOCAL_TESTS_CONF=$T/confpain r p/f
check "T57 an exported PAIN_CMD is kept, not overwritten" '[ $rc = 0 ]'
# T58-T60 (#2228): --pre-push runs only "# local-only" suites
PP=$T/pp; mkdir -p "$PP/tools"; cp "$D0/tools/run-local-tests" "$PP/tools/"
printf 'q/\techo CI-SUITE\nq/\techo HOST-SUITE  # local-only\n' > "$T/confpp"
RT=$PP/tools/run-local-tests LOCAL_TESTS_CONF=$T/confpp r --pre-push q/f
check "T58 --pre-push: only the local-only suite runs" '[ $rc = 0 ] && grep -q "^ok   echo HOST-SUITE$" "$T/o" && ! grep -q CI-SUITE "$T/o"'
check "T59 --pre-push: says 1 left to CI" 'grep -q "pre-push: 1 mapped suite(s) left to CI" "$T/o"'
RT=$PP/tools/run-local-tests LOCAL_TESTS_CONF=$T/confpp r q/f
check "T60 no flag: both suites run, as before" 'grep -q "^ok   echo CI-SUITE" "$T/o" && grep -q "^ok   echo HOST-SUITE" "$T/o"'
# T61-T64 (#2329): the unsafe-verify scan runs first; on a fail no suite runs
U=$T/u; mkdir -p "$U/tools" "$U/tests" "$U/q"; cp "$D0/tools/run-local-tests" "$U/tools/"
cp "$D0/tests/test_no_unsafe_user_verify.sh" "$U/tests/"
printf 'q/\ttouch "$RLT_MARK"\n' > "$T/confu"
export RLT_MARK=$T/mark
SA=system'd-analyze'  # split: the scan must not flag this file
printf '#!/bin/bash\n%s --user verify x.service\n' "$SA" > "$U/q/bad.sh"
rm -f "$RLT_MARK"
RT=$U/tools/run-local-tests LOCAL_TESTS_CONF=$T/confu RUN_LOCAL_TESTS_SHELLCHECK=0 r q/f
check "T61 unsafe line: exit 1, its line printed" '[ $rc = 1 ] && grep -q "^FAIL bash tests/test_no_unsafe_user_verify.sh" "$T/o" && grep -q "q/bad.sh:2" "$T/o"'
check "T62 unsafe line: the marker suite did not run" '[ ! -e "$RLT_MARK" ]'
rm "$U/q/bad.sh"
RT=$U/tools/run-local-tests LOCAL_TESTS_CONF=$T/confu RUN_LOCAL_TESTS_SHELLCHECK=0 r q/f
check "T63 clean tree: scan ok, marker suite runs" '[ $rc = 0 ] && grep -q "^ok   bash tests/test_no_unsafe_user_verify.sh" "$T/o" && [ -e "$RLT_MARK" ]'
printf '#!/bin/bash\n%s --user verify x.service\n' "$SA" > "$U/q/bad.sh"
RT=$U/tools/run-local-tests LOCAL_TESTS_CONF=$T/confu r --list q/f
check "T64 --list does not run the scan" '[ $rc = 0 ] && ! grep -q unsafe "$T/o"'
# T65 (#4876): a failing unittest shows its AssertionError message, not just "FAIL: test"
printf 'import unittest\nclass C(unittest.TestCase):\n    def test_x(self): self.fail("budget: 4 jobs, sum 2400s NUMBERS-SHOWN")\nunittest.main()\n' > "$T/ut.py"
printf 'u/\tpython3 -I %s/ut.py\n' "$T" > "$T/confut"
LOCAL_TESTS_CONF=$T/confut r u/f
check "T65 failing unittest: the assertion message is in the FAIL output" '[ $rc = 1 ] && grep -q "NUMBERS-SHOWN" "$T/o"'
echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
