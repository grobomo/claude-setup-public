#!/bin/bash
# Tests for post-ssh-logins.py with a fake journalctl (JSON lines from a
# file, --after-cursor and -n 1 supported) and a fake gh. No network.
# shellcheck disable=SC2016,SC2034
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/journalctl" <<'J'
#!/usr/bin/env python3
import os, sys
lines = open(os.environ["FJ"]).read().splitlines()
a = sys.argv[1:]
if os.path.exists(os.environ.get("FJHINT", "/nonexistent")):
    # No access, like real journalctl: the hint only in text modes
    if "json" not in a:
        print("Hint: You are currently not seeing messages from other users and the system.", file=sys.stderr)
    print("-- No entries --" if "json" not in a else ""); sys.exit(0)
if "-n" in a and a[a.index("-n") + 1] == "0":
    sys.exit(0)
if "-n" in a:
    print(lines[-1] if lines else ""); sys.exit(0)
if "--since" in a:
    import json
    t = int(a[a.index("--since") + 1].lstrip("@"))
    lines = [l for l in lines if int(json.loads(l)["__REALTIME_TIMESTAMP"]) / 1e6 >= t]
    print("\n".join(lines)); sys.exit(0)
cur = [x.split("=", 1)[1] for x in a if x.startswith("--after-cursor=")]
if cur:
    import json
    idx = [i for i, l in enumerate(lines) if json.loads(l)["__CURSOR"] == cur[0]]
    lines = lines[idx[0] + 1:] if idx else lines
print("\n".join(lines))
J
cat > "$T/gh" <<'G'
#!/bin/sh
[ -e "$FGHFAIL" ] && { echo "HTTP 502" >&2; exit 1; }
printf "%s" "$*" | tr "\n" "~" >> "$POSTS"; echo >> "$POSTS"; echo "{}"
G
cat > "$T/last" <<'L'
#!/bin/sh
cat "$FL" 2>/dev/null; echo; echo "wtmp begins 2026-12-01T00:00:00+00:00"
L
chmod +x "$T/journalctl" "$T/gh" "$T/last"
export JOURNALCTL=$T/journalctl GH=$T/gh LAST=$T/last FL=$T/wtmp FJHINT=$T/hint FJ=$T/j POSTS=$T/posts FGHFAIL=$T/fail \
  ACCEPTED_FILE=$T/none ALERT_REPO=o/priv ALERT_ISSUE=3 STATE=$T/cursor TZ=UTC
n=0
add() {  # add "MESSAGE"
  n=$((n+1)); printf '{"__CURSOR":"c%s","__REALTIME_TIMESTAMP":"%s000000","MESSAGE":"%s"}\n' "$n" "$((1796700000+n*60))" "$1" >> "$FJ"
}
P="python3 -I $D/post-ssh-logins.py"
add "Server listening on 0.0.0.0 port 22."
out=$($P); rc=$?
check "1 first run: baseline only, nothing posted" '[ $rc -eq 0 ] && [[ "$out" == *baseline* ]] && [ ! -s "$POSTS" ] && [ "$(cat "$STATE")" = c1 ]'
add "Invalid user bob from 203.0.113.9 port 4000"
add "Failed password for invalid user bob from 203.0.113.9 port 4000 ssh2"
add "Accepted publickey for alice from 198.51.100.7 port 5000 ssh2: ED25519 SHA256:abcdefghijk"
out=$($P); rc=$?
check "2 one accepted key login: one comment, details, @owner, [L4 ssh-login-alert] tag (#434)" '[ $rc -eq 0 ] && [ "$(wc -l < "$POSTS")" = 1 ] && grep -q "repos/o/priv/issues/3/comments" "$POSTS" && grep -q "alice" "$POSTS" && grep -q "198.51.100.7" "$POSTS" && grep -q "publickey" "$POSTS" && grep -q "@o" "$POSTS" && grep -q "body=\[L4 ssh-login-alert\] " "$POSTS"'
check "3 failed and invalid attempts are not posted" '! grep -q "bob" "$POSTS"'
check "4 cursor moved to the last line read" '[ "$(cat "$STATE")" = c4 ]'
out=$($P); rc=$?
check "5 nothing new: nothing posted" '[ $rc -eq 0 ] && [ "$(wc -l < "$POSTS")" = 1 ]'
add "Accepted publickey for alice from 198.51.100.7 port 5001 ssh2: ED25519 SHA256:abcdefghijk"
add "Accepted publickey for alice from 198.51.100.8 port 5002 ssh2: ED25519 SHA256:abcdefghijk"
out=$($P)
check "6 two logins in one minute: ONE comment with both" '[ "$(wc -l < "$POSTS")" = 2 ] && tail -n 1 "$POSTS" | grep -q "198.51.100.8" && tail -n 1 "$POSTS" | grep -q "2 SSH logins"'
add "Accepted password for alice from 192.0.2.5 port 6000 ssh2"
out=$($P)
check "7 password login: loud warning (key-only should forbid it)" 'tail -n 1 "$POSTS" | grep -q "PASSWORD"'
add "Accepted publickey for alice from 198.51.100.7 port 5003 ssh2: ED25519 SHA256:abcdefghijk"
touch "$FGHFAIL"; out=$($P 2>&1); rc=$?
check "8 GitHub down: exit 1, cursor NOT moved (retried next run)" '[ $rc -eq 1 ] && [ "$(cat "$STATE")" = c7 ]'
rm -f "$FGHFAIL"; out=$($P); rc=$?
check "9 GitHub back: the missed login is posted" '[ $rc -eq 0 ] && tail -n 1 "$POSTS" | grep -q "port 5003\|198.51.100.7" && [ "$(cat "$STATE")" = c8 ]'
out=$(ALERT_ISSUE='' $P 2>&1); rc=$?
check "10 no config: clear error, exit 2" '[ $rc -eq 2 ] && [[ "$out" == *ALERT_ISSUE* ]]'

# --- #1095: cut-off cursor file / disk full ---
cp "$POSTS" "$T/posts.keep"; : > "$POSTS"
: > "$STATE"; touch -d "@$((1796700000+4*60+30))" "$STATE"
out=$($P 2>&1); rc=$?
check "10a empty cursor: exit 0, re-reads journal since its mtime, posts those logins" '[ $rc -eq 0 ] && [[ "$out" == *unreadable* ]] && grep -q "4 SSH logins" "$POSTS" && [ "$(cat "$STATE")" = c8 ]'
printf 'abc' > "$T/x"; : > "$POSTS"
add "Accepted publickey for alice from 198.51.100.7 port 5004 ssh2: ED25519 SHA256:abcdefghijk"
cp "$STATE" "$T/state.before"
out=$(python3 -I -c 'import importlib.util as u, os, errno, sys
f = u.spec_from_file_location("m", sys.argv[1]); m = u.module_from_spec(f); f.loader.exec_module(m)
def full(fd): raise OSError(errno.ENOSPC, "No space left on device")
os.fsync = full
sys.exit(m.main())' "$D/post-ssh-logins.py" 2>&1); rc=$?
check "10b disk full on cursor save: non-zero exit, old cursor byte-identical, no .tmp" '[ $rc -ne 0 ] && cmp -s "$STATE" "$T/state.before" && [ ! -e "$STATE.tmp" ]'
out=$($P 2>&1); rc=$?
check "10c next run: cursor moves on, login not lost" '[ $rc -eq 0 ] && [ "$(cat "$STATE")" = c9 ]'
: > "$STATE.file"; touch -d "@$((1796700000+60))" "$STATE.file"
check "10d empty .file bookmark is read as its mtime, not 0 (no flood)" 'python3 -I -c "
import importlib.util as u, sys
f = u.spec_from_file_location(\"m\", sys.argv[1]); m = u.module_from_spec(f); f.loader.exec_module(m)
sys.exit(0 if m.read_epoch(sys.argv[2], 7) == 1796700060 else 1)" "$D/post-ssh-logins.py" "$STATE.file" 2>/dev/null'
rm -f "$STATE.file"; cp "$T/posts.keep" "$POSTS"

# --- #369: no journal access -> loud warning + wtmp fallback ---
# Journal entries now carry a real-style cursor with t=<hex usec>.
iso() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%S+00:00; }
wtmp() {  # wtmp USER IP EPOCH: newest-first, like last(1)
  { printf '%-8s pts/1        %-15s %s - %s  (00:01)\n' "$1" "$2" "$(iso "$3")" "$(iso "$3")"; cat "$FL" 2>/dev/null; } > "$FL.new"; mv "$FL.new" "$FL"
}
B=1796800000  # journal "goes quiet" here
printf '{"__CURSOR":"s=ab;i=9;t=%x;x=1","__REALTIME_TIMESTAMP":"%s000000","MESSAGE":"Accepted publickey for alice from 198.51.100.7 port 7000 ssh2: ED25519 SHA256:k"}\n' "$((B*1000000))" "$B" > "$FJ"
printf 's=ab;i=9;t=%x;x=1' "$((B*1000000))" > "$STATE"
wtmp alice 198.51.100.7 "$B"           # the login the journal saw
printf 'reboot   system boot  0.0.0.0         %s   still running\n' "$(iso $((B+30)))" > "$FL.r"; cat "$FL.r" "$FL" > "$FL.new"; mv "$FL.new" "$FL"
wtmp carol 0.0.0.0 $((B+40))           # local console login
wtmp mallory 203.0.113.66 $((B+120))
wtmp alice 198.51.100.9 $((B+180))
touch "$FJHINT"; : > "$POSTS"
out=$($P 2>&1); rc=$?
check "11 journal hint: exit 1 + warning comment" '[ $rc -eq 1 ] && grep -q "WARNING.*cannot read sshd.*journalctl hint" "$POSTS" && grep -q "systemd-journal" "$POSTS"'
check "12 wtmp fallback posts the missed logins, marked" 'grep -q "mallory.*203.0.113.66.*from wtmp, key unknown" "$POSTS" && grep -q "198.51.100.9" "$POSTS" && grep -q "2 SSH logins" "$POSTS"'
check "13 not posted: login before the cursor, reboot, local" '! grep -q "198.51.100.7\|reboot\|carol" "$POSTS"'
out=$($P 2>&1); rc=$?
check "14 same day again: exit 1, no 2nd warning, no repost" '[ $rc -eq 1 ] && [ "$(wc -l < "$POSTS")" = 2 ]'
wtmp eve 192.0.2.44 $((B+600))
out=$($P 2>&1)
check "15 new wtmp login: only it is posted" '[ "$(wc -l < "$POSTS")" = 3 ] && tail -n 1 "$POSTS" | grep -q "eve" && ! tail -n 1 "$POSTS" | grep -q mallory'
echo 2000-01-01 > "$STATE.warned"; out=$($P 2>&1)
check "16 next day: warning again" 'tail -n 1 "$POSTS" | grep -q WARNING'
touch "$FGHFAIL"; wtmp zed 192.0.2.45 $((B+700)); out=$($P 2>&1); rc=$?
rm -f "$FGHFAIL"; out=$($P 2>&1)
check "17 GitHub down in fallback: login posted on retry" '[ $rc -eq 1 ] && tail -n 1 "$POSTS" | grep -q zed'
# Check 2: no hint, but the sshd query is empty and wtmp is newer.
rm -f "$FJHINT" "$STATE.wtmp" "$STATE.warned"; : > "$POSTS"
out=$($P 2>&1); rc=$?
check "18 no hint, journal empty, wtmp newer: exit 1 + warning + fallback" '[ $rc -eq 1 ] && grep -q "WARNING.*wtmp has newer" "$POSTS" && grep -q mallory "$POSTS"'
: > "$FL"; wtmp alice 198.51.100.7 $((B+1)); rm -f "$STATE.wtmp"; : > "$POSTS"
out=$($P 2>&1); rc=$?
check "19 wtmp login 1s after the cursor (same login): no alarm" '[ $rc -eq 0 ] && [ ! -s "$POSTS" ]'
add "Accepted publickey for alice from 198.51.100.7 port 7001 ssh2: ED25519 SHA256:k"
echo 1 > "$STATE.wtmp"; out=$($P 2>&1); rc=$?
check "20 journal readable again: normal post, fallback bookmark reset" '[ $rc -eq 0 ] && grep -q "port 7001\|1 SSH login" "$POSTS" && [ ! -e "$STATE.wtmp" ]'

# --- #370: copy file (root unit) gives the key back while the journal is closed ---
AF=$T/accepted.jsonl; export ACCEPTED_FILE=$AF
C=$((B+2000))
cp_line() {  # cp_line EPOCH PORT
  printf '{"__CURSOR":"x","__REALTIME_TIMESTAMP":"%s000000","MESSAGE":"Accepted publickey for alice from 198.51.100.7 port %s ssh2: ED25519 SHA256:copykey"}\n' "$1" "$2" >> "$AF"
}
printf 's=ab;i=9;t=%x;x=1' "$((B*1000000))" > "$STATE"
rm -f "$STATE.file" "$STATE.wtmp" "$STATE.warned" "$FL"; : > "$POSTS"; : > "$AF"
touch "$FJHINT"
cp_line "$C" 8000; wtmp alice 198.51.100.7 "$C"
out=$($P 2>&1); rc=$?
check "21 copy file: login posted WITH key, no warning, exit 0" '[ $rc -eq 0 ] && [ "$(wc -l < "$POSTS")" = 1 ] && grep -q "key ED25519 SHA256:copykey" "$POSTS" && ! grep -q "WARNING\|wtmp" "$POSTS"'
out=$($P 2>&1); rc=$?
check "22 again: nothing reposted" '[ $rc -eq 0 ] && [ "$(wc -l < "$POSTS")" = 1 ]'
check "23 journal cursor untouched" '[ "$(cat "$STATE")" = "s=ab;i=9;t=$(printf %x $((B*1000000)));x=1" ]'
cp_line $((C+60)) 8001; wtmp alice 198.51.100.7 $((C+60))
out=$($P 2>&1)
check "24 new line: only it is posted" '[ "$(wc -l < "$POSTS")" = 2 ] && tail -n 1 "$POSTS" | grep -q "port 8001\|198.51.100.7" && ! tail -n 1 "$POSTS" | grep -q "2 SSH logins"'
wtmp mallory 203.0.113.66 $((C+300))   # in wtmp, NOT in the file: copier dead
out=$($P 2>&1); rc=$?
check "25 stale file (wtmp has a login it lacks): wtmp fallback + warning" '[ $rc -eq 1 ] && grep -q "WARNING" "$POSTS" && grep -q "mallory" "$POSTS"'
rm -f "$AF"; rm -f "$STATE.warned" "$STATE.wtmp"; : > "$POSTS"
out=$($P 2>&1); rc=$?
check "26 no copy file: wtmp fallback as before" '[ $rc -eq 1 ] && grep -q "WARNING" "$POSTS"'
printf 'garbage\n{"__REALTIME_TIMESTAMP":"x"}\n' > "$AF"; cp_line $((C+400)) 8002; : > "$FL"; wtmp alice 198.51.100.7 $((C+400)); : > "$POSTS"; rm -f "$STATE.file"
out=$($P 2>&1); rc=$?
check "27 bad lines in the file are skipped" '[ $rc -eq 0 ] && grep -q "port 8002\|copykey" "$POSTS"'

echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
