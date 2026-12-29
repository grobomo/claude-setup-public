#!/usr/bin/env bash
# #3845: run_survey.py and run_change.py refuse a provider profile
# that tools/check-console-provider refuses: exit 2, its line on
# stderr, nothing written to --out. The shipped profile still runs.
# Usage: bash tests/test_console_provider_gate.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
M=$D/modules/console-runner
P=$M/providers/fake-console.json
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
RC=$("$D/tools/render-consent" no-billing | tail -n 1)
edit() { python3 -I -c '
import json, sys
p = json.load(open(sys.argv[1])); exec(sys.argv[3])
json.dump(p, open(sys.argv[2], "w"))' "$P" "$T/$1.json" "$2"; }
edit nodeny 'p["deny_labels"] = []'
edit noid 'p["allow_pages"] = ["{base}/servers$"]'
common=(--driver fake --server-id srv-1 --ip 203.0.113.10
  --hostname h --base http://127.0.0.1:9)
try() { # NAME TOOL JSON
  local n=$1 tool=$2 j=$3 o=$T/out_$1 want
  want=$(python3 -I "$D/tools/check-console-provider" "$j")
  if [ "$tool" = survey ]; then
    python3 -I "$M/run_survey.py" "${common[@]}" --provider "$j" \
      --profile no-billing --accepted "$RC" --out "$o" \
      --sink-file "$T/sink" 2>"$T/err"; rc=$?
  else
    python3 -I "$M/run_change.py" "${common[@]}" --provider "$j" \
      --pubkey-file "$T/k" --survey "$T/nosurvey" --survey-ok x \
      --approved x --out "$o" --sink-file "$T/sink" 2>"$T/err"; rc=$?
  fi
  if [ $rc = 2 ] && [ "$(cat "$T/err")" = "$want" ] &&
     [ -n "$want" ] && [ ! -e "$o/actions.jsonl" ]
  then ok "$n"; else bad "$n (rc=$rc err=$(head -c 200 "$T/err"))"; fi
}
echo "ssh-ed25519 AAAA test" > "$T/k"
try survey-empty-deny survey "$T/nodeny.json"
try survey-no-id survey "$T/noid.json"
try change-empty-deny change "$T/nodeny.json"
try change-no-id change "$T/noid.json"
python3 -I - "$D" "$T" "$RC" >"$T/good.out" 2>&1 <<'PY'
import os, subprocess, sys
D, T, rc = sys.argv[1:4]
M = os.path.join(D, "modules", "console-runner")
sys.path.insert(0, M)
from fake_console import FakeConsole
c = FakeConsole()
r = subprocess.run([sys.executable, "-I", os.path.join(M, "run_survey.py"),
    "--driver", "fake", "--provider", os.path.join(M, "providers", "fake-console.json"),
    "--profile", "no-billing", "--accepted", rc, "--server-id", "srv-1",
    "--ip", "203.0.113.10", "--hostname", "web1.example.test", "--base", c.base,
    "--sink-file", T + "/sink", "--out", T + "/good"],
    capture_output=True, text=True)
print(r.stdout, r.stderr)
PY
if grep -q "survey done" "$T/good/actions.jsonl"
then ok "shipped profile: survey done"
else bad "shipped profile: $(head -c 200 "$T/good.out")"; fi
echo "failed $fails"; [ "$fails" = 0 ]
