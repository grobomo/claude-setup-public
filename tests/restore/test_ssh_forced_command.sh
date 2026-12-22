#!/bin/bash
# ship-backup over a real sshd on a high port with a test key whose
# authorized_keys line forces receive-backup (#1834, plan step 1b).
# Skips (exit 0, one SKIP line) if sshd or ssh-keygen is missing.
# Also shows the key cannot run any other command.
set -u
R=$(cd "$(dirname "$0")/../.." && pwd)
SSHD=$(command -v sshd)
for p in /usr/sbin/sshd /sbin/sshd; do
    [ -z "$SSHD" ] && [ -x "$p" ] && SSHD=$p
done
if [ -z "$SSHD" ] || ! command -v ssh-keygen >/dev/null || ! command -v ssh >/dev/null; then
    echo "SKIP: sshd or ssh client missing; the live drill covers this"
    exit 0
fi
T=$(mktemp -d)
trap 'kill $(cat "$T/sshd.pid" 2>/dev/null) 2>/dev/null; rm -rf "$T"' EXIT
fail() { echo "FAIL: $*"; [ -f "$T/sshd.log" ] && tail -5 "$T/sshd.log"; exit 1; }

ssh-keygen -q -t ed25519 -N "" -f "$T/host" || fail host key
ssh-keygen -q -t ed25519 -N "" -f "$T/client" || fail client key
PORT=$((20000 + RANDOM % 20000))
printf 'command="RECEIVE_FAKE_DISK_PCT=1 RECEIVE_DIR=%s/backups DEADMAN_DIR=%s/dm %s/modules/restore/receive-backup",restrict %s\n' \
    "$T" "$T" "$R" "$(cat "$T/client.pub")" > "$T/authorized_keys"
cat > "$T/sshd_config" <<CFG
Port $PORT
ListenAddress 127.0.0.1
HostKey $T/host
PidFile $T/sshd.pid
AuthorizedKeysFile $T/authorized_keys
PasswordAuthentication no
KbdInteractiveAuthentication no
UsePAM no
StrictModes no
CFG
"$SSHD" -f "$T/sshd_config" -E "$T/sshd.log" || fail sshd did not start
for _ in $(seq 50); do
    (exec 3<>/dev/tcp/127.0.0.1/$PORT) 2>/dev/null && break
    sleep 0.1
done
SSH="ssh -T -o BatchMode=yes -o ConnectTimeout=5 -o IdentitiesOnly=yes"
SSH="$SSH -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no"
SSH="$SSH -o LogLevel=ERROR -i $T/client -p $PORT"
# the test key must work at all, else skip (sandbox without login rights)
if ! $SSH 127.0.0.1 true </dev/null >/dev/null 2>&1 && ! grep -q "Accepted publickey" "$T/sshd.log"; then
    echo "SKIP: sshd cannot log this user in here: $(tail -1 "$T/sshd.log")"
    exit 0
fi

# 1. round trip: ship-backup through ssh gives a verified copy
python3 -I - "$T/hub.db" <<'PY' || fail make db
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("CREATE TABLE event (id INTEGER PRIMARY KEY, body TEXT)")
c.executemany("INSERT INTO event VALUES (?, ?)", [(i, "e") for i in range(1, 6)])
c.commit()
PY
echo 1700000000 > "$T/clock"
export HUB_DB="$T/hub.db" SHIP_DIR="$T/ship" SHIP_CLOCK_FILE="$T/clock"
export RECEIVE_CLOCK_FILE="$T/clock" SHIP_SEND_CMD="$SSH 127.0.0.1"
OUT=$("$R/modules/restore/ship-backup" 2>&1) || fail "ship failed: $OUT"
echo "$OUT" | grep -q "last_event_id=5" || fail "bad output: $OUT"
test -f "$T/backups/hub-1700000000.db" || fail "no copy on the receiver"
test -f "$T/dm/backup-ok" || fail "no backup-ok"
grep -q receive-ok "$T/backups/receive.log" || fail "no receive-ok"
echo "ok: round trip over ssh"

# 2. forced command: a client command is ignored, never run
$SSH 127.0.0.1 "touch $T/pwned" </dev/null >/dev/null 2>&1
test -e "$T/pwned" && fail "client command ran"
echo "ok: client command ignored"

echo "PASS"
