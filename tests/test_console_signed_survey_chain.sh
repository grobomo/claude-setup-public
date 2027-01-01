#!/usr/bin/env bash
# #4204 (pin of #1199): the step 3 intake file signs a survey in, end to end
# on the fake console: credential_intake.py intake, run_survey.py with
# --credential and --sign-in-user, survey_summary, log check, export, delete.
# Hermetic: temp dir, fake console on a free port, no network.
# Usage: bash tests/test_console_signed_survey_chain.sh
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
M=$D/modules/console-runner
T=$(mktemp -d)
FPID=
trap '[ -n "$FPID" ] && kill "$FPID" 2>/dev/null; rm -rf "$T"' EXIT
fails=0
t() { if [ "$2" = 0 ]; then echo "ok   $1"; else echo "FAIL $1  got: ${3:-}"; fails=$((fails+1)); fi; }
tb() { local n=$1; shift; if [ "$@" ]; then t "$n" 0; else t "$n" 1 "$*"; fi; }
py() { python3 -I "$M/$1" "${@:2}"; }

PW=Fake-Chain-pw-4204
# fake console that needs a login (password = the intake secret) and
# approves MFA in a loop; prints its base URL first
python3 -I -c '
import sys, time
sys.path.insert(0, sys.argv[1])
from fake_console import FakeConsole
c = FakeConsole(password=sys.argv[2], require_login=True)
print(c.base, flush=True)
while True:
    c.approve_mfa()
    time.sleep(0.1)' "$M" "$PW" >"$T/base" 2>"$T/fake.err" &
FPID=$!
for _ in $(seq 50); do [ -s "$T/base" ] && break; sleep 0.1; done
BASE=$(head -1 "$T/base")
tb "fake console started" -n "$BASE"

ID=srv-1 IP=203.0.113.10 HOST=web1.example.test
# keep a long MFA wait: a busy host must not time the sign-in out (#4143)
python3 -I -c '
import json, sys
p = json.load(open(sys.argv[1]))
p["sign_in"]["mfa_wait_s"] = 60
json.dump(p, open(sys.argv[2], "w"))' "$M/providers/fake-console.json" "$T/prov.json"
PROV=$T/prov.json
RC=$D/tools/render-consent
CONSENT=$("$RC" no-billing | tail -1)
SINK=$T/sink CRED=$T/cred ILOG=$T/intake.log

printf '%s\n' "$PW" | py credential_intake.py intake \
  --path "$CRED" --owner none --timer local --ttl 600 --log-file "$ILOG"
t "credential intake exits 0" $?
tb "credential file exists" -f "$CRED"
tb "credential file mode 0600" "$(stat -c %a "$CRED" 2>/dev/null)" = 600

py run_survey.py --driver fake --provider "$PROV" --profile no-billing \
  --accepted "$CONSENT" --server-id $ID --ip $IP --hostname $HOST \
  --base "$BASE" --render-consent "$RC" --sink-file "$SINK" --out "$T/survey" \
  --credential "$CRED" --sign-in-user alice >"$T/survey.out" 2>"$T/survey.err"
t "signed run_survey exits 0" $? "$(head -c 300 "$T/survey.err")"
ACTS=$(python3 -I -c '
import json, sys
for l in open(sys.argv[1]): print(json.loads(l)["action"])' "$T/survey/actions.jsonl" 2>&1)
case $ACTS in *"signed in (MFA approved)"*) r=0;; *) r=1;; esac
t "log has signed in (MFA approved)" $r "$ACTS"
tb "log ends with session closed" "$(printf '%s\n' "$ACTS" | tail -1)" = "session closed"
case $ACTS in *"$PW"*) r=1;; *) r=0;; esac
t "log does not hold the password" $r
if grep -rqF "$PW" "$T/survey" "$SINK" 2>/dev/null; then r=1; else r=0; fi
t "no survey file or sink line holds the password" $r

SUM=$(py survey_summary.py --survey "$T/survey" --server-id $ID --ip $IP --hostname $HOST)
t "survey_summary exits 0" $?
case $(printf '%s\n' "$SUM" | tail -1) in "survey ok $ID "*) r=0;; *) r=1;; esac
t "survey ok line printed" $r "$SUM"

sed 's/^/Dec 27 10:00:00 loghost console-runner: /' "$SINK" >"$T/syslog"
out=$(py log_sender.py check --local "$T/survey/actions.jsonl" --received "$T/syslog")
t "log check exits 0" $? "$out"
out=$(py export_session.py --session "$T/survey" --out "$T/survey.tar.gz" 2>&1)
t "export exits 0" $? "$out"

py credential_intake.py delete --path "$CRED" --why stop --log-file "$ILOG"
t "credential delete exits 0" $?
tb "credential file is gone" ! -e "$CRED"

[ "$fails" = 0 ] && echo "all ok" || echo "$fails FAILED"
exit $((fails>0))
