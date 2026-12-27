#!/usr/bin/env bash
# #3593 (pin of #1199): the customer flow end to end on the fake console,
# in how-to order (wiki/howto/assisted-console-run.md): consent, survey,
# survey summary, change line, change, change summary, log-host check.
# Usage: bash tests/test_console_session_chain.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
M=$D/modules/console-runner
T=$(mktemp -d)
FPID=
trap '[ -n "$FPID" ] && kill "$FPID" 2>/dev/null; rm -rf "$T"' EXIT
fails=0
t() { # NAME OK(0/1) [GOT]
  if [ "$2" = 0 ]; then echo "ok   $1"; else echo "FAIL $1  got: ${3:-}"; fails=$((fails+1)); fi
}
tb() { # NAME TEST-ARGS...: ok when `[ ARGS ]` holds
  local n=$1; shift
  if [ "$@" ]; then t "$n" 0; else t "$n" 1 "$*"; fi
}
py() { python3 -I "$M/$1" "${@:2}"; }

# fake console: a launcher prints its base URL, then waits to be killed
python3 -I -c '
import sys, time
sys.path.insert(0, sys.argv[1])
from fake_console import FakeConsole
c = FakeConsole()
print(c.base, flush=True)
time.sleep(600)' "$M" >"$T/base" 2>"$T/fake.err" &
FPID=$!
for _ in $(seq 50); do [ -s "$T/base" ] && break; sleep 0.1; done
BASE=$(head -1 "$T/base")
tb "fake console started" -n "$BASE"

ID=srv-1 IP=203.0.113.10 HOST=web1.example.test
PROV=$M/providers/fake-console.json
RC=$D/tools/render-consent
SINK=$T/sink
KEY="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIexampleexampleexampleexample test@example"
echo "$KEY" >"$T/key.pub"
CONSENT=$("$RC" no-billing | tail -1)

py run_survey.py --driver fake --provider "$PROV" --profile no-billing \
  --accepted "$CONSENT" --server-id $ID --ip $IP --hostname $HOST \
  --base "$BASE" --render-consent "$RC" --sink-file "$SINK" --out "$T/survey"
t "run_survey exits 0" $? 
SUM=$(py survey_summary.py --survey "$T/survey" --server-id $ID --ip $IP --hostname $HOST)
t "survey_summary exits 0" $?
OK=$(printf '%s\n' "$SUM" | tail -1)
case $OK in "survey ok $ID "*) r=0;; *) r=1;; esac
t "survey ok line printed" $r "$OK"

LINE=$(py run_change.py --print-line --server-id $ID --pubkey-file "$T/key.pub")
t "run_change --print-line exits 0" $?
chg() { # SURVEY_OK OUT
  py run_change.py --driver fake --provider "$PROV" --server-id $ID --ip $IP \
    --hostname $HOST --base "$BASE" --pubkey-file "$T/key.pub" \
    --survey "$T/survey" --survey-ok "$1" --approved "$LINE" \
    --sink-file "$SINK" --out "$2" 2>/dev/null
}

# one character of the survey ok line changed: refused, sink untouched
before=$(wc -l <"$SINK")
last=${OK: -1}; [ "$last" = 0 ] && new=1 || new=0
chg "${OK%?}$new" "$T/bad"
rc=$?
tb "changed survey ok exits 2" "$rc" = 2
after=$(wc -l <"$SINK")
tb "changed survey ok adds no sink line" "$after" = "$before"
tb "changed survey ok writes no log" ! -e "$T/bad"

chg "$OK" "$T/change"
t "run_change exits 0" $?
CS=$(py change_summary.py --change "$T/change" --server-id $ID --ip $IP --hostname $HOST)
t "change_summary exits 0" $?
case $(printf '%s\n' "$CS" | tail -1) in
  "change done $ID "[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]) r=0;;
  *) r=1;; esac
t "last line is change done ID + 12 hex" $r "$CS"

# the log host's copy: syslog format, one prefix per line
sed 's/^/Dec 27 10:00:00 loghost console-runner: /' "$SINK" >"$T/syslog"
for s in survey change; do
  n=$(wc -l <"$T/$s/actions.jsonl")
  out=$(py log_sender.py check --local "$T/$s/actions.jsonl" --received "$T/syslog")
  rc=$?
  t "log check $s exits 0" $rc "$out"
  case $out in "OK: $n lines,"*) r=0;; *) r=1;; esac
  t "log check $s names $n lines" $r "$out"
done

[ "$fails" = 0 ] && echo "all ok" || echo "$fails FAILED"
exit $((fails>0))
