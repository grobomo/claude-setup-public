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
echo "PASS good-one 1s"; echo "FAIL bad-one 2s"; echo "    detail-ONE line a" >&2
echo "    detail-ONE line b" >&2; echo "FAIL bad-two 1s"; echo "    detail-TWO" >&2
echo "PASS good-two 1s"; echo "3 scenarios: 1 pass, 2 fail, 0 skip"; exit 1
X
cat >"$T/run-one" <<'X'
#!/bin/bash
echo "PASS good-one 1s"; echo "FAIL bad-one 2s"; echo "    boom detail" >&2
echo "2 scenarios: 1 pass, 1 fail, 0 skip"; exit 1
X
printf '#!/bin/bash\necho "PASS a 1s"; echo "1 scenarios: 1 pass, 0 fail, 0 skip"\n' >"$T/run-green"
printf '#!/bin/bash\necho "PASS a 1s"; sleep 5\n' >"$T/run-hang"
printf '#!/bin/bash\necho "FAIL hung-red 1s"; echo "    red-before-hang" >&2; sleep 5\n' >"$T/run-redhang"
printf '#!/bin/bash\necho "Traceback oops" >&2; exit 3\n' >"$T/run-dead"
chmod +x "$T"/run-* "$T/pain"
runjob() { rm -f "$T/pains"; RED_SCENARIO_INLINE=1 RUN_ALL="$T/$1" PAIN_RAISE="$T/pain" bash "$J"; }
# PAIN_RAISE is run through python3 -I; the fake must be python
printf 'import sys\nopen(sys.argv[0].rsplit("/",1)[0]+"/pains","a").write(" ".join(sys.argv[1:])+"\\n")\n' >"$T/pain"
npains() { [ -f "$T/pains" ] && wc -l <"$T/pains" || echo 0; }
chk "manifest: daily at 05:15" \
  "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m[\"at\"]==\"05:15\" and m[\"timeout\"]<=60 else 1)' '$J.json'"
chk "job is executable" "[ -x '$J' ]"
runjob run-one; rc=$?
chk "one red scenario: job exits 0" "[ $rc = 0 ]"
chk "one red scenario: exactly one pain" "[ \$(npains) = 1 ]"
chk "pain names the scenario and kind" "grep -q -- '--kind scenario_red.*--subject bad-one' '$T/pains'"
chk "pain carries the red output" "grep -q 'boom detail' '$T/pains'"
runjob run-red
chk "two red scenarios: two pains" "[ \$(npains) = 2 ]"
chk "each pain has only its own scenario's output" \
  "grep -- '--subject bad-one' '$T/pains' | grep -q 'detail-ONE line a.*detail-ONE line b' && ! grep -- '--subject bad-one' '$T/pains' | grep -q 'detail-TWO' && grep -- '--subject bad-two' '$T/pains' | grep -q 'detail-TWO' && ! grep -- '--subject bad-two' '$T/pains' | grep -q 'detail-ONE'"
runjob run-green
chk "green run: no pain" "[ \$(npains) = 0 ]"
runjob run-dead
chk "runner dies: one pain for the runner" "[ \$(npains) = 1 ] && grep -q -- '--subject run-all-scenarios' '$T/pains'"
RED_SCENARIO_TMO=1 runjob run-hang
chk "hung run: one pain naming the timeout" \
  "[ \$(npains) = 1 ] && grep -q -- '--subject run-all-scenarios.*timed out after 1 s' '$T/pains'"
RED_SCENARIO_TMO=1 runjob run-redhang
chk "red line before a hang still raises its pain" \
  "grep -q -- '--subject hung-red.*red-before-hang' '$T/pains' && grep -q 'timed out after 1 s' '$T/pains'"
chk "listed by jobs.py" \
  "CLOCK_JOBS_DIR='$(dirname "$J")' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^red-scenario-check'"
printf '#!/bin/bash\necho "$*" >"%s/sdrun"\n' "$T" >"$T/fake-sd"; chmod +x "$T/fake-sd"
SYSTEMD_RUN="$T/fake-sd" bash "$J"; rc=$?
chk "tick starts a detached unit and returns" \
  "[ $rc = 0 ] && grep -q -- '--no-block' '$T/sdrun' && grep -q -- '--unit=red-scenario-check-run' '$T/sdrun' && grep -q 'RED_SCENARIO_INLINE=1' '$T/sdrun'"
chk "real runner is the default" "grep -q 'tests/harness/run-all-scenarios' '$J'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
