#!/bin/bash
# Tests for modules/pain/producers/{ci-failing,main-red} (#2296): a fake gh
# on PATH; each producer's stdout is piped into its sensor.
cd "$(dirname "$0")/.." || exit 1
P=modules/pain/producers
S=modules/pain/sensors
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/bin"
cat > "$T/bin/gh" <<'GH'
#!/bin/bash
# fake gh: logs args; FAKE_GH_FAIL=1 fails; main-only data when --branch main
echo "$*" >> "$FAKE_GH_LOG"
[ "$FAKE_GH_FAIL" = 1 ] && { echo boom >&2; exit 4; }
case "$*" in
*--branch\ main*) cat "$FAKE_GH_MAIN" ;;
*) cat "$FAKE_GH_ALL" ;;
esac
GH
chmod +x "$T/bin/gh"
export PATH="$T/bin:$PATH" FAKE_GH_LOG="$T/log" FAKE_GH_MAIN="$T/main.json" FAKE_GH_ALL="$T/all.json"
fail=0
ck() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got $2 want $3"; fail=1; fi; }

# runs the producer into a file, then the sensor on it; echoes "prod sensor"
run() { # producer sensor envvar
  "$P/$1" > "$T/out" 2>/dev/null; local p=$?
  env "$3=$T/out" python3 -I "$S/$2" >/dev/null 2>&1; echo "$p $?"
}

# ci-failing: healthy (failure only on a non-main push branch)
cat > "$T/all.json" <<J
[{"workflowName":"e2e-log","headBranch":"main","event":"push","conclusion":"success","createdAt":"2026-12-22T10:00:00Z"},
 {"workflowName":"e2e-log","headBranch":"x","event":"push","conclusion":"failure","createdAt":"2026-12-22T10:00:00Z"}]
J
ck "ci healthy" "$(run ci-failing ci-failing PAIN_CI_RUNS_FILE)" "0 0"
cat > "$T/all.json" <<J
[{"workflowName":"e2e-log","headBranch":"x","event":"pull_request","conclusion":"failure","createdAt":"2026-12-22T10:00:00Z"}]
J
ck "ci pain" "$(run ci-failing ci-failing PAIN_CI_RUNS_FILE)" "0 1"
ck "ci output" "$(grep -c '"name": "e2e-log"' "$T/out")" "1"
ck "ci createdAt" "$(grep -c '"createdAt": "2026-12-22T10:00:00Z"' "$T/out")" "1"
ck "ci asks createdAt" "$(grep -c -m1 createdAt "$T/log")" "1"

# main-red
echo '[{"conclusion":"success","createdAt":"2026-12-22T10:00:00Z","status":"completed"},
{"conclusion":"failure","createdAt":"2026-12-22T09:00:00Z","status":"completed"}]' > "$T/main.json"
: > "$T/log"
ck "main healthy" "$(run main-red main-red PAIN_MAIN_RUNS_FILE)" "0 0"
ck "main passes --branch main" "$(grep -c -- '--branch main' "$T/log")" "1"
echo '[{"conclusion":"failure","createdAt":"2026-12-22T10:00:00Z","status":"completed"}]' > "$T/main.json"
ck "main pain" "$(run main-red main-red PAIN_MAIN_RUNS_FILE)" "0 1"
# ci-failing must not filter by branch
: > "$T/log"; "$P/ci-failing" >/dev/null
ck "ci has no --branch" "$(grep -c -- '--branch' "$T/log")" "0"

# gh error -> non-zero, no output, no file written
for p in ci-failing main-red; do
  out=$(FAKE_GH_FAIL=1 "$P/$p" 2>/dev/null) && r=n || r=y
  ck "$p gh error nonzero" "$r" "y"
  ck "$p gh error silent" "$out" ""
done
# gh timeout
printf '#!/bin/bash\nsleep 5\n' > "$T/bin/gh"
PAIN_GH_TIMEOUT=1 "$P/main-red" >/dev/null 2>&1 && r=n || r=y; ck "timeout nonzero" "$r" "y"
# bad json from gh
printf '#!/bin/bash\necho notjson\n' > "$T/bin/gh"
"$P/ci-failing" >/dev/null 2>&1 && r=n || r=y; ck "bad json nonzero" "$r" "y"
exit $fail
