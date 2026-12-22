#!/bin/bash
# Tests for post-vpn-logins.py and snapshot-wireguard-handshakes.sh
# with fakes (snapshot file, gh, wg). No network, no root.
# shellcheck disable=SC2016,SC2034
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/bin/sh
[ -e "$FGHFAIL" ] && { echo "HTTP 502" >&2; exit 1; }
printf "%s" "$*" | tr "\n" "~" >> "$POSTS"; echo >> "$POSTS"; echo "{}"
G
chmod +x "$T/gh"
A=AAAAAAAAaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa=
B=BBBBBBBBbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb=
export GH=$T/gh POSTS=$T/posts FGHFAIL=$T/fail SNAPSHOT=$T/snap \
  NAMES=$T/names STATE=$T/state.json ALERT_REPO=o/priv ALERT_ISSUE=3 TZ=UTC
echo "$A phone1" > "$NAMES"
now=$(date +%s)
snap() { printf '%s\t%s\n%s\t%s\n' "$A" "$1" "$B" "$2" > "$SNAPSHOT"; }
P="python3 -I $D/post-vpn-logins.py"
posts() { [ -f "$POSTS" ] && wc -l < "$POSTS" || echo 0; }

snap $((now-7200)) 0
out=$($P); rc=$?
check "1 first run: baseline only" '[ $rc -eq 0 ] && [[ "$out" == *baseline* ]] && [ "$(posts)" = 0 ]'
out=$($P); rc=$?
check "2 nothing new: no post" '[ $rc -eq 0 ] && [ "$(posts)" = 0 ]'
snap $((now-60)) 0
out=$($P); rc=$?
check "3 back after 2 h: one post, name, @owner, [L4 vpn-login-alert] tag (#434)" '[ $rc -eq 0 ] && [ "$(posts)" = 1 ] && grep -q "phone1" "$POSTS" && grep -q "back after 2.0 h" "$POSTS" && grep -q "@o " "$POSTS" && grep -q "body=\[L4 vpn-login-alert\] " "$POSTS" && grep -q "issues/3/comments" "$POSTS"'
snap $((now-10)) 0
out=$($P)
check "4 next handshake 50 s later: no post" '[ "$(posts)" = 1 ]'
snap $((now-10+600)) $((now))
out=$($P)
check "5 new peer + short gap: one post, new peer only, unknown key shortened" '[ "$(posts)" = 2 ] && tail -n 1 "$POSTS" | grep -q "BBBBBBBB\.\.\." && tail -n 1 "$POSTS" | grep -q "first handshake" && ! tail -n 1 "$POSTS" | grep -q phone1'
snap $((now+9000)) $((now+9000))
out=$($P)
check "6 two peers back: ONE comment, 2 VPN logins" '[ "$(posts)" = 3 ] && tail -n 1 "$POSTS" | grep -q "2 VPN logins"'
snap $((now+20000)) $((now+9000))
touch "$FGHFAIL"; out=$($P 2>&1); rc=$?
check "7 GitHub down: exit 1, state not moved" '[ $rc -eq 1 ] && grep -q "$((now+9000))" "$STATE" && ! grep -q "$((now+20000))" "$STATE"'
rm -f "$FGHFAIL"; out=$($P); rc=$?
check "8 GitHub back: missed login posted" '[ $rc -eq 0 ] && [ "$(posts)" = 4 ] && grep -q "$((now+20000))" "$STATE"'
touch -d "10 minutes ago" "$SNAPSHOT"; out=$($P 2>&1); rc=$?
check "9 stale snapshot: exit 3, no post" '[ $rc -eq 3 ] && [[ "$out" == *old* ]] && [ "$(posts)" = 4 ]'
out=$(SNAPSHOT=$T/none $P 2>&1); rc=$?
check "10 no snapshot: exit 3" '[ $rc -eq 3 ] && [[ "$out" == *snapshot* ]]'
out=$(ALERT_ISSUE='' $P 2>&1); rc=$?
check "11 no config: exit 2" '[ $rc -eq 2 ] && [[ "$out" == *ALERT_ISSUE* ]]'

# SAY set: post through the secretary outbox (Updates bell, #169)
cat > "$T/say" <<'Y'
#!/bin/sh
[ -e "$FSAYFAIL" ] && { echo "db locked" >&2; exit 1; }
printf "%s" "$*" | tr "\n" "~" >> "$SAID"; echo >> "$SAID"
Y
chmod +x "$T/say"
export SAID=$T/said FSAYFAIL=$T/sayfail
snap $((now+40000)) $((now+9000))
out=$(SAY=$T/say $P); rc=$?
check "15 SAY set: outbox gets it with the exempt L4 service voice (#2165), gh not used (#434)" '[ $rc -eq 0 ] && [ "$(posts)" = 4 ] && grep -q "^say --as L4 service o/priv#3 \[L4 vpn-login-alert\] @o 1 VPN login" "$SAID" && grep -q "$((now+40000))" "$STATE"'
snap $((now+60000)) $((now+9000))
touch "$FSAYFAIL"; out=$(SAY=$T/say $P 2>&1); rc=$?
check "16 outbox fails: exit 1, state not moved" '[ $rc -eq 1 ] && ! grep -q "$((now+60000))" "$STATE"'
rm -f "$FSAYFAIL"

# #1095: a cut-off state file must not stop the alert
enospc() {  # run main() with fsync failing like a full disk
  python3 -I -c 'import importlib.util as u, os, errno, sys
f = u.spec_from_file_location("m", sys.argv[1]); m = u.module_from_spec(f); f.loader.exec_module(m)
def full(fd): raise OSError(errno.ENOSPC, "No space left on device")
os.fsync = full
sys.exit(m.main())' "$D/post-vpn-logins.py"
}
X=$((now+90000))
: > "$STATE"; touch -d "@$X" "$STATE"; rm -f "$STATE.bad"; : > "$POSTS"
printf '%s\t%s\n%s\t%s\n' "$A" $((X-100)) "$B" $((X+100)) > "$SNAPSHOT"
out=$($P 2>&1); rc=$?
check "17 empty state: exit 0, kept as .bad, rebuilt note, only the login after the mtime posts" '[ $rc -eq 0 ] && [ -e "$STATE.bad" ] && [ "$(posts)" = 1 ] && grep -q "VPN state was unreadable; rebuilt" "$POSTS" && grep -q "BBBBBBBB" "$POSTS" && ! grep -q phone1 "$POSTS" && grep -q "$((X+100))" "$STATE"'
out=$($P 2>&1); rc=$?
check "18 next run: normal again, no second note" '[ $rc -eq 0 ] && [ "$(posts)" = 1 ]'
echo "{bad" > "$STATE"; touch -d "@$X" "$STATE"; rm -f "$STATE.bad"; : > "$POSTS"
printf '%s\t%s\n' "$A" $((X-100)) > "$SNAPSHOT"
out=$($P 2>&1); rc=$?
check "19 garbage state, no new login: exit 0, note only" '[ $rc -eq 0 ] && [ "$(posts)" = 1 ] && grep -q "unreadable; rebuilt" "$POSTS" && ! grep -q "VPN login" "$POSTS"'
echo "" > "$STATE"; touch -d "@$X" "$STATE"; rm -f "$STATE.bad"; : > "$POSTS"; touch "$FGHFAIL"
out=$($P 2>&1); rc=$?
check "20 empty state + GitHub down: exit 1, file not moved (retry works)" '[ $rc -eq 1 ] && [ ! -e "$STATE.bad" ] && [ -e "$STATE" ]'
rm -f "$FGHFAIL"; out=$($P 2>&1); rc=$?
check "21 GitHub back: note posted, state rebuilt" '[ $rc -eq 0 ] && grep -q "unreadable; rebuilt" "$POSTS" && [ -e "$STATE.bad" ]'
echo "{\"$A\": $((X-100))}" > "$STATE"; cp "$STATE" "$T/state.before"; : > "$POSTS"
printf '%s\t%s\n' "$A" $((X+5000)) > "$SNAPSHOT"
out=$(enospc 2>&1); rc=$?
check "22 disk full on save: exit 1, old state byte-identical, no .tmp" '[ $rc -eq 1 ] && cmp -s "$STATE" "$T/state.before" && [ ! -e "$STATE.tmp" ] && [[ "$out" == *"No space"* ]]'
echo "{bad" > "$STATE"; touch -d "@$X" "$STATE"; rm -f "$STATE.bad"; : > "$POSTS"
printf '%s\t%s\n' "$A" $((X+5000)) > "$SNAPSHOT"
out=$(enospc 2>&1); rc=$?
check "22b rebuild + save fails: exit 1, bad state kept in place (#1095)" '[ $rc -eq 1 ] && [ "$(cat "$STATE")" = "{bad" ] && [ ! -e "$STATE.tmp" ] && [[ "$out" == *"cannot save state"* ]]'
: > "$POSTS"; out=$($P 2>&1); rc=$?
check "22c next run rebuilds again, not a silent baseline" '[ $rc -eq 0 ] && grep -q "unreadable; rebuilt" "$POSTS" && grep -q "$((X+5000))" "$STATE" && [ -e "$STATE.bad" ]'
mkdir -p "$T/ro"; echo "{\"$A\": $((X-100))}" > "$T/ro/s.json"; chmod 500 "$T/ro"
out=$(STATE=$T/ro/s.json $P 2>&1); rc=$?
if [ "$(id -u)" = 0 ]; then echo "SKIP  23 read-only dir (root)"; else
check "23 read-only state dir: exit 1, old state intact" '[ $rc -eq 1 ] && grep -q "$((X-100))" "$T/ro/s.json"'; fi
chmod 700 "$T/ro"

# snapshot script, fake wg
mkdir -p "$T/run"
cat > "$T/wg" <<'W'
#!/bin/sh
[ -e "$FWGFAIL" ] && exit 1
[ "$*" = "show wg0 latest-handshakes" ] || exit 9
printf 'KEY1\t123\n'
W
chmod +x "$T/wg"
S="sh $D/snapshot-wireguard-handshakes.sh"
G=$(id -gn)
export WG=$T/wg OUT=$T/run/latest FWGFAIL=$T/wgfail
out=$(GROUP=$G $S 2>&1); rc=$?
check "12 snapshot written, mode 0640, group" '[ $rc -eq 0 ] && grep -q "KEY1" "$OUT" && [ "$(stat -c %a "$OUT")" = 640 ] && [ "$(stat -c %G "$OUT")" = "$G" ]'
touch "$FWGFAIL"; out=$(GROUP=$G $S 2>&1); rc=$?
check "13 wg fails: exit 1, old file kept, no temp left" '[ $rc -eq 1 ] && grep -q KEY1 "$OUT" && [ "$(ls -A "$T/run" | wc -l)" = 1 ]'
rm -f "$FWGFAIL"; out=$($S 2>&1); rc=$?
check "14 no GROUP: exit 2" '[ $rc -eq 2 ]'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
