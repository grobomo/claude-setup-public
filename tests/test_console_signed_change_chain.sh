#!/usr/bin/env bash
# #1199 (pin of #1199): a signed survey, then a signed change, on the fake
# console that needs a login: each session signs in with a credential file
# of its own (the runner deletes the file at stop), so the change takes a
# second intake (#4856),
# change_summary accepts the sign-in block, no file holds the password.
# Hermetic: temp dir, fake console on a free port, no network.
# Usage: bash tests/test_console_signed_change_chain.sh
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

PW=Fake-Change-pw-1199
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
python3 -I -c '
import json, sys
p = json.load(open(sys.argv[1]))
p["sign_in"]["mfa_wait_s"] = 60
json.dump(p, open(sys.argv[2], "w"))' "$M/providers/fake-console.json" "$T/prov.json"
PROV=$T/prov.json
RC=$D/tools/render-consent
CONSENT=$("$RC" no-billing | tail -1)
SINK=$T/sink CRED=$T/cred ILOG=$T/intake.log
echo "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIexampleexampleexampleexample test@example" >"$T/key.pub"

printf '%s\n' "$PW" | py credential_intake.py intake \
  --path "$CRED" --owner none --timer local --ttl 600 --log-file "$ILOG"
t "credential intake exits 0" $?

py run_survey.py --driver fake --provider "$PROV" --profile no-billing \
  --accepted "$CONSENT" --server-id $ID --ip $IP --hostname $HOST \
  --base "$BASE" --render-consent "$RC" --sink-file "$SINK" --out "$T/survey" \
  --credential "$CRED" --sign-in-user alice >"$T/survey.out" 2>"$T/survey.err"
t "signed run_survey exits 0" $? "$(head -c 300 "$T/survey.err")"
OK=$(py survey_summary.py --survey "$T/survey" --server-id $ID --ip $IP --hostname $HOST | tail -1)
case $OK in "survey ok $ID "*) r=0;; *) r=1;; esac
t "survey ok line printed" $r "$OK"

tb "survey credential file is gone after the survey" ! -e "$CRED"
CRED2=$T/cred2
printf '%s\n' "$PW" | py credential_intake.py intake \
  --path "$CRED2" --owner none --timer local --ttl 600 --log-file "$ILOG"
t "second credential intake exits 0" $?

LINE=$(py run_change.py --print-line --server-id $ID --pubkey-file "$T/key.pub")
chg() { # OUT [EXTRA...]
  local o=$1; shift
  py run_change.py --driver fake --provider "$PROV" --server-id $ID --ip $IP \
    --hostname $HOST --base "$BASE" --pubkey-file "$T/key.pub" \
    --survey "$T/survey" --survey-ok "$OK" --approved "$LINE" \
    --sink-file "$SINK" --out "$o" "$@" 2>"$T/chg.err"
}

# a half pair is refused before any log
chg "$T/half" --credential "$CRED2"
tb "--credential without --sign-in-user exits 2" $? = 2
tb "half pair writes no log" ! -e "$T/half"

chg "$T/change" --credential "$CRED2" --sign-in-user alice
t "signed run_change exits 0" $? "$(head -c 300 "$T/chg.err")"
ACTS=$(python3 -I -c '
import json, sys
for l in open(sys.argv[1]): print(json.loads(l)["action"])' "$T/change/actions.jsonl" 2>&1)
case $ACTS in *"signed in (MFA approved)"*) r=0;; *) r=1;; esac
t "change log has signed in (MFA approved)" $r "$ACTS"
tb "change log ends with session closed" "$(printf '%s\n' "$ACTS" | tail -1)" = "session closed"
CS=$(py change_summary.py --change "$T/change" --server-id $ID --ip $IP --hostname $HOST)
t "change_summary accepts the sign-in block" $? "$CS"
case $(printf '%s\n' "$CS" | tail -1) in "change done $ID "*) r=0;; *) r=1;; esac
t "change done line printed" $r "$CS"
if grep -rqF "$PW" "$T/change" "$T/survey" "$SINK" 2>/dev/null; then r=1; else r=0; fi
t "no session file or sink line holds the password" $r

sed 's/^/Dec 27 10:00:00 loghost console-runner: /' "$SINK" >"$T/syslog"
out=$(py log_sender.py check --local "$T/change/actions.jsonl" --received "$T/syslog")
t "change log check exits 0" $? "$out"

tb "change credential file is gone after the change" ! -e "$CRED2"
py credential_intake.py delete --path "$CRED2" --why stop --log-file "$ILOG"
tb "second credential file is gone" ! -e "$CRED2"

[ "$fails" = 0 ] && echo "all ok" || echo "$fails FAILED"
exit $((fails>0))
