#!/bin/bash
# Tests for copy-sshd-accepted.py and install-sshd-accepted-copy.sh
# with a fake journalctl. No root, no systemd.
# shellcheck disable=SC2016,SC2034
H=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/journalctl" <<'J'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
open(os.environ["ARGS"], "a").write(" ".join(a) + "\n")
if os.path.exists(os.environ.get("FAIL", "/nonexistent")):
    print("boom", file=sys.stderr); sys.exit(1)
lines = open(os.environ["FJ"]).read().splitlines()
cur = [x.split("=", 1)[1] for x in a if x.startswith("--after-cursor=")]
if cur:
    idx = [i for i, l in enumerate(lines) if json.loads(l)["__CURSOR"] == cur[0]]
    lines = lines[idx[0] + 1:] if idx else lines
print("\n".join(lines))
J
chmod +x "$T/journalctl"
export JOURNALCTL=$T/journalctl FJ=$T/j ARGS=$T/args FAIL=$T/fail DIR=$T/d
mkdir "$DIR"
E='python3 -I '$H'/copy-sshd-accepted.py'
j() { printf '{"__CURSOR":"c%s","__REALTIME_TIMESTAMP":"%s","MESSAGE":"%s","_PID":"99","SECRET":"x"}\n' "$1" "$1" "$2" >> "$FJ"; }
j 1 "Server listening on 0.0.0.0 port 22."
j 2 "Failed password for invalid user bob from 203.0.113.9 port 4000 ssh2"
j 3 "Accepted publickey for alice from 198.51.100.7 port 5000 ssh2: ED25519 SHA256:abc"
j 4 "pam_unix(sshd:session): session opened for user alice"
out=$($E 2>&1); rc=$?
A=$DIR/accepted.jsonl
check "1 first run: only the Accepted line is copied" '[ $rc -eq 0 ] && [ "$(wc -l < "$A")" = 1 ] && grep -q "SHA256:abc" "$A" && ! grep -q "bob\|listening\|pam_unix" "$A"'
check "2 only 3 fields copied (no _PID, no other data)" 'python3 -c "import json,sys; e=json.loads(open(sys.argv[1]).read()); assert sorted(e)==[\"MESSAGE\",\"__CURSOR\",\"__REALTIME_TIMESTAMP\"]" "$A"'
check "3 cursor saved to the last line read" '[ "$(cat "$DIR/cursor")" = c4 ]'
check "4 file mode 0640" '[ "$(stat -c %a "$A")" = 640 ]'
out=$($E 2>&1)
check "5 second run uses --after-cursor, copies nothing new" '[ "$(wc -l < "$A")" = 1 ] && tail -n 1 "$ARGS" | grep -q -- "--after-cursor=c4"'
j 5 "Accepted publickey for alice from 198.51.100.8 port 5001 ssh2: ED25519 SHA256:abc"
out=$($E 2>&1)
check "6 new login appended" '[ "$(wc -l < "$A")" = 2 ] && tail -n 1 "$A" | grep -q 198.51.100.8'
j 6 "Accepted publickey for alice from 198.51.100.9 port 5002 ssh2: ED25519 SHA256:abc"
touch "$FAIL"; out=$($E 2>&1); rc=$?
check "7 journalctl fails: exit 1, cursor not moved" '[ $rc -eq 1 ] && [ "$(cat "$DIR/cursor")" = c5 ]'
rm -f "$FAIL"; out=$($E 2>&1)
check "8 retried: missed login copied once" '[ "$(wc -l < "$A")" = 3 ]'
# trim: big file keeps the newest lines
python3 - "$A" <<'P'
import sys
open(sys.argv[1], "w").write(("x" * 500 + "\n") * 3000)
P
j 7 "Accepted publickey for alice from 198.51.100.10 port 5003 ssh2: ED25519 SHA256:abc"
out=$($E 2>&1)
check "9 over 1 MiB: trimmed to 2000 lines, newest kept" '[ "$(wc -l < "$A")" = 2000 ] && tail -n 1 "$A" | grep -q 198.51.100.10'
# installer, into a fake root
R=$T/root; mkdir "$R" "$T/bin"
# #2927: a left-over drop-in folder of an old timer
mkdir -p "$R/etc/systemd/system/wg-handshakes-snapshot.service.d"
touch "$R/etc/systemd/system/wg-handshakes-snapshot.service.d/group.conf"
printf '#!/bin/sh\necho "$*" >> %s/sc\n' "$T" > "$T/bin/sc"; chmod +x "$T/bin/sc"
out=$(ROOT=$R SYSTEMCTL=$T/bin/sc sh "$H/install-sshd-accepted-copy.sh" "$(id -un)" 2>&1); rc=$?
check "10 installer: dir 2750, script, units, folded timer enabled" '[ $rc -eq 0 ] && [ "$(stat -c %a "$R/var/lib/claude-sshd-accepted")" = 2750 ] && [ -x "$R/usr/local/lib/claude-setup/copy-sshd-accepted.py" ] && [ -f "$R/etc/systemd/system/login-root-jobs.timer" ] && [ ! -e "$R/etc/systemd/system/copy-sshd-accepted.timer" ] && grep -q "enable --now login-root-jobs.timer" "$T/sc"'
check "10b installer: old wg-handshakes-snapshot.service.d removed" '[ ! -e "$R/etc/systemd/system/wg-handshakes-snapshot.service.d" ]'
out=$(sh "$H/install-sshd-accepted-copy.sh" nosuchuser 2>&1); rc=$?
check "11 installer: unknown user refused" '[ $rc -eq 1 ]'
# #1095: the cursor is saved atomically (disk full keeps the old one)
j 99 "Accepted publickey for alice from 198.51.100.9 port 5009 ssh2: ED25519 SHA256:abc"
cp "$DIR/cursor" "$T/cursor.before"
out=$(python3 -I -c 'import importlib.util as u, os, errno, sys
f = u.spec_from_file_location("m", sys.argv[1]); m = u.module_from_spec(f); f.loader.exec_module(m)
def full(fd): raise OSError(errno.ENOSPC, "No space left on device")
os.fsync = full
sys.exit(m.main())' "$H/copy-sshd-accepted.py" 2>&1); rc=$?
check "12 disk full on cursor save: non-zero exit, old cursor intact, no .tmp" '[ $rc -ne 0 ] && cmp -s "$DIR/cursor" "$T/cursor.before" && [ ! -e "$DIR/cursor.tmp" ]'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
