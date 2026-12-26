#!/bin/bash
# #762: a new test file or a modules/ change must select the orphan
# check (#473) in tools/run-local-tests; a README must not.
D=$(cd "$(dirname "$0")/.." && pwd)
unset LOCAL_TESTS_CONF
O="bash tests/test_no_orphan_tests.sh"
fail=0
sel() { (cd "$D" && tools/run-local-tests --list "$1") | grep -qxF "$O"; }
ck() { if sel "$2"; then got=yes; else got=no; fi
  if [ "$got" = "$1" ]; then echo "ok   $2 -> $got"; else echo "FAIL $2 -> $got (want $1)"; fail=1; fi; }
ck yes tests/test_brand_new_thing.sh
ck yes tests/test_x.py
ck yes modules/foo/bar/thing.sh
ck yes tools/ci-only-tests.txt
ck no README.md
ck no wiki/lessons/762-x.md
# untracked new test is seen by the orphan check itself
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/tests" "$T/tools/local-tests.d" "$T/.github/workflows"
git -C "$T" init -q; touch "$T/tools/ci-only-tests.txt" "$T/.github/workflows/test-modules.yml" "$T/tools/local-tests.d/a.conf"
git -C "$T" add -A; echo > "$T/tests/test_new.sh"
if env D="$T" bash "$D/tests/test_no_orphan_tests.sh" 2>&1 | grep -q "orphan test: tests/test_new.sh"; then echo "ok   untracked orphan caught"; else echo "FAIL untracked orphan missed"; fail=1; fi
# a Python test file is checked too (#801)
mkdir -p "$T/modules/m/tests"; echo > "$T/modules/m/tests/test_py.py"
if env D="$T" bash "$D/tests/test_no_orphan_tests.sh" 2>&1 | grep -q "orphan test: modules/m/tests/test_py.py"; then echo "ok   python orphan caught"; else echo "FAIL python orphan missed"; fail=1; fi
# #2214: only tests/test_queue_N_steps.sh may read a NNNN steps file
S=wiki/queue/1234; echo "cat $S.steps" > "$T/tests/test_other.sh"
echo "cat $S.steps" > "$T/tests/test_queue_1234_steps.sh"
echo 'cat wiki/queue/12.steps' > "$T/tests/test_short.sh"
out=$(env D="$T" bash "$D/tests/test_no_orphan_tests.sh" 2>&1)
if grep -q "steps reader: tests/test_other.sh" <<<"$out" && ! grep -q "steps reader: tests/test_queue_1234_steps.sh" <<<"$out" && ! grep -q "steps reader: tests/test_short.sh" <<<"$out"; then echo "ok   steps reader caught, own test and short number allowed"; else echo "FAIL steps reader rule: $out"; fail=1; fi
# #3235: subfolder tests are checked too
mkdir -p "$T/tests/sub"; echo > "$T/tests/sub/test_new.sh"
echo > "$T/tests/sub/test_loop.py"
echo 'python3 tests/sub/test_loop.py' > "$T/tests/test_run.sh"
echo 'cat '"$S"'.steps' > "$T/tests/sub/test_reader.sh"
out=$(env D="$T" bash "$D/tests/test_no_orphan_tests.sh" 2>&1)
c() { if grep -q "$2" <<<"$out"; then g=yes; else g=no; fi
  if [ "$g" = "$1" ]; then echo "ok   $3"; else echo "FAIL $3: $out"; fail=1; fi; }
c yes "orphan test: tests/sub/test_new.sh" "subfolder orphan caught"
c no "orphan test: tests/sub/test_loop.py" "named by top-level test, folder and stem"
c yes "steps reader: tests/sub/test_reader.sh" "subfolder steps reader caught"
echo 'python3 tests/sub/test_loop_two.py' > "$T/tests/test_run.sh"
out=$(env D="$T" bash "$D/tests/test_no_orphan_tests.sh" 2>&1)
c yes "orphan test: tests/sub/test_loop.py" "test_loop_two does not name test_loop"
exit $fail
