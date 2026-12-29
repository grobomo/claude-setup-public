#!/bin/bash
# Test (#3968): weekly-deep-review runs run-deep-review on a
# frozen rc tag only on Sunday. Date pinned (WDR_DOW), fake
# reviewer and board, stub tree with a real git origin.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs.d
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
JOB=${WDR_JOB:-$J/weekly-deep-review}
[ -x "$JOB" ] && ok "job executable" || no "job not executable"
sed -n 2p "$JOB" | grep -q '^# Clock user job (#[^)]*): ..*' \
  && ok "line 2 header" || no "line 2 header"
python3 -I - "$J/weekly-deep-review.json" <<'PY' && ok "manifest" || no "manifest"
import json, sys
m = json.load(open(sys.argv[1]))
assert m["at"] == "03:30" and m["tz"] == "America/Chicago" and m["timeout"] == 60, m
PY
# origin repo, then a clone holding the job and the tool
g() { git -C "$1" -c user.name=t -c user.email=t@x "${@:2}"; }
git init -q -b main "$T/origin" && mkdir -p "$T/origin/wiki" "$T/origin/tools" && echo x > "$T/origin/tools/a"
echo "Claim: the sky is green." > "$T/origin/wiki/page.md"
g "$T/origin" add -A && g "$T/origin" commit -qm init
git clone -q "$T/origin" "$T/w"
mkdir -p "$T/w/tools" "$T/w/modules/clock/user-jobs.d" "$T/home"
cp "$R/tools/run-deep-review" "$T/w/tools/"
cp "$JOB" "$T/w/modules/clock/user-jobs.d/weekly-deep-review"
# fake reviewer: a finding only for a tree with the false claim
cat > "$T/rev" <<'R'
#!/bin/bash
grep -rq "sky is green" . && echo "FINDING: false claim | wiki/page.md:1 sky is not green"
exit 0
R
printf '#!/bin/bash\necho "Parked: #77 $2"\n' > "$T/board"
cp "$T/rev" "$T/w/tools/run-deep-review-agent"
cp "$T/board" "$T/w/tools/board"
chmod +x "$T/w/tools/run-deep-review-agent" "$T/w/tools/board"
cp "$R/tests/lib/fake-systemd-run" "$T/sdr"; chmod +x "$T/sdr"
run() { # DOW -> runs the job, waits for the detached tool
  rm -rf "$T/home/.local" "$A"; mkdir -p "$T/w/wiki/releases"
  HOME=$T/home SYSTEMD_RUN=$T/sdr WDR_DOW=$1 WDR_TAG=v9.9.9-rc1 \
    bash "$T/w/modules/clock/user-jobs.d/weekly-deep-review" 2>&1
}
A=$T/w/wiki/releases/v9.9.9-audit.md
cards() { grep -c 'card #77' "$A" 2>/dev/null; }
out=$(run 7)
[ "$(cards)" = 1 ] && ok "Sunday: false claim gets one card" || no "Sunday: cards=$(cards) out=$out"
git -C "$T/w" rev-parse -q --verify refs/tags/v9.9.9-rc1 >/dev/null \
  && ok "frozen tag made" || no "no tag"
# clean tree: change origin, fresh clone state
echo fine > "$T/origin/wiki/page.md"
g "$T/origin" add -A; g "$T/origin" commit -qm clean
git -C "$T/w" tag -d v9.9.9-rc1 >/dev/null
out=$(run 7)
[ "$(cards)" = 0 ] && ok "Sunday, clean tree: no card" || no "clean tree: cards=$(cards) out=$out"
for d in 1 2 3 4 5 6; do
  git -C "$T/w" tag -d v9.9.9-rc1 >/dev/null 2>&1
  out=$(run $d)
  if [ ! -e "$A" ] \
     && [ ! -d "$T/home/.local" ] && echo "$out" | grep -q 'not Sunday' \
     && ! git -C "$T/w" rev-parse -q --verify refs/tags/v9.9.9-rc1 >/dev/null
  then ok "weekday $d: run-deep-review not called"
  else no "weekday $d: called ($out)"; fi
done
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
