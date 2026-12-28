#!/bin/bash
# cloud-cert expiry check -> master-log: cert.expiring and
# cert.check-failed (#2983), cert.not-installed (#3705). S=path overrides the script.
# shellcheck disable=SC2034  # J, RC are read inside eval strings
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$R/modules/security/cloud-cert/check-cloud-cert-expiry.sh}
T=$(mktemp -d /tmp/cloud-cert-ml-XXXXXX)
trap 'rm -rf "$T"' EXIT
export MASTER_LOG_CMD=$R/tools/master-log MASTER_LOG_JOURNAL=0
export MASTER_LOG_DIR=$T/ml
J=$MASTER_LOG_DIR/master.jsonl
F=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; F=1; fi; }
printf '#!/bin/sh\nexit 0\n' >"$T/board"; chmod +x "$T/board"
export BOARD_CMD=$T/board
mk() { openssl req -x509 -newkey rsa:2048 -nodes -keyout "$T/k" -out "$1" -days "$2" -subj /CN=t 2>/dev/null; }
run() { CLOUD_CERT_STATE=$T/st$3 bash "$S" "$1" >/dev/null 2>&1; }
mk "$T/good.crt" 90; mk "$T/soon.crt" 3
run "$T/good.crt" x 1; RC=$?
chk "1 quiet run rc 0, no line" '[ $RC = 0 ] && [ ! -s "$J" ]'
run "$T/soon.crt" x 2; RC=$?
chk "2 expiring: rc 1, one line, right fields" \
  '[ $RC = 1 ] && [ "$(wc -l <"$J")" = 1 ] && grep -q "\"part\": *\"cloud-cert\"" "$J" && grep -q "cert.expiring" "$J" && grep -q "\"level\": *2" "$J" && grep -q "\"subject\": *\"soon.crt\"" "$J"'
: >"$T/empty.crt"; run "$T/empty.crt" x 3; RC=$?
chk "3 unreadable: rc 1, one failed line" \
  '[ $RC = 1 ] && [ "$(grep -c cert.check-failed "$J")" = 1 ] && [ "$(wc -l <"$J")" = 2 ]'
MASTER_LOG_CMD=/nonexistent run "$T/soon.crt" x 4; RC=$?
chk "4 missing master-log: still rc 1" '[ $RC = 1 ]'
MASTER_LOG_CMD=/nonexistent run "$T/good.crt" x 5; RC=$?
chk "5 missing master-log: quiet run rc 0" '[ $RC = 0 ]'
run "$T/none.crt" x 6; RC=$?
chk "6 no file: rc 0, one not-installed line at level 1" \
  '[ $RC = 0 ] && [ "$(wc -l <"$J")" = 3 ] && tail -1 "$J" | grep -q cert.not-installed && tail -1 "$J" | grep -q "\"level\": *1"'
exit $F
