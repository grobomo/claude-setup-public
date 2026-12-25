#!/bin/bash
# Test for the clock job red-scenario-check (#3038): a fake runner with one
# red scenario makes exactly one pain; a green run makes none; a runner that
# dies makes one; the job really runs the runner (mutation: skip it).
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d/red-scenario-check"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
export HOME="$T/home"; mkdir -p "$HOME"
printf '#!/bin/bash\necho "$*" >>"%s/pains"\n' "$T" >"$T/pain"
cat >"$T/run-red" <<'X'
#!/bin/bash
echo "PASS good-one 1s"; echo "FAIL bad-one 2s"; echo "FAIL bad-two 1s"
echo "3 scenarios: 1 pass, 2 fail, 0 skip"; echo "    boom detail" >&2; exit 1
X
cat >"$T/run-one" <<'X'
#!/bin/bash
echo "PASS good-one 1s"; echo "FAIL bad-one 2s"; echo "2 scenarios: 1 pass, 1 fail, 0 skip"
echo "    boom detail" >&2; exit 1
X
printf '#!/bin/bash\necho "PASS a 1s"; echo "1 scenarios: 1 pass, 0 fail, 0 skip"\n' >"$T/run-green"
printf '#!/bin/bash\necho "Traceback oops" >&2; exit 3\n' >"$T/run-dead"
chmod +x "$T"/run-* "$T/pain"
runjob() { rm -f "$T/pains"; RUN_ALL="$T/$1" PAIN_RAISE="$T/pain" bash "$J"; }
# PAIN_RAISE is run through python3 -I; the fake must be python
printf 'import sys\nopen(sys.argv[0].rsplit("/",1)[0]+"/pains","a").write(" ".join(sys.argv[1:])+"\\n")\n' >"$T/pain"
npains() { [ -f "$T/pains" ] && wc -l <"$T/pains" || echo 0; }
chk "manifest: daily at 05:15" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m[\"at\"]==\"05:15\" and m[\"timeout\"]>=600 else 1)' '$J.json'"
chk "job is executable" "[ -x '$J' ]"
runjob run-one; rc=$?
chk "one red scenario: job exits 0" "[ $rc = 0 ]"
chk "one red scenario: exactly one pain" "[ \$(npains) = 1 ]"
chk "pain names the scenario and kind" "grep -q -- '--kind scenario_red.*--subject bad-one' '$T/pains'"
chk "pain carries the red output" "grep -q 'boom detail' '$T/pains'"
runjob run-red
chk "two red scenarios: two pains" "[ \$(npains) = 2 ]"
runjob run-green
chk "green run: no pain" "[ \$(npains) = 0 ]"
runjob run-dead
chk "runner dies: one pain for the runner" "[ \$(npains) = 1 ] && grep -q -- '--subject run-all-scenarios' '$T/pains'"
chk "listed by jobs.py" \
  "CLOCK_JOBS_DIR='$(dirname "$J")' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^red-scenario-check'"
chk "real runner is the default" "grep -q 'tests/harness/run-all-scenarios' '$J'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
