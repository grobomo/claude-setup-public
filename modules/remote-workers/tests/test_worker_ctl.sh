#!/usr/bin/env bash
# Container test for worker-ctl + worker-launch (#337, plan
# wiki/plans/vps2-workers.md step 1): real users, real sudo rule,
# real sshd with the forced-command key line.
# CREATES USERS, A SUDOERS FILE AND AN SSHD. Run only as root in a
# throwaway container or CI (needs python3 sudo openssh-server
# openssh-clients procps-ng util-linux shadow-utils).
# Usage: bash tests/test_worker_ctl.sh
# shellcheck disable=SC2016,SC2034  # check strings are eval'd later
set -u
[ "$(id -u)" = 0 ] || { echo "FATAL: run as root, in a throwaway container only"; exit 1; }
[ "${CI:-}" = true ] || [ -f /.dockerenv ] || [ -f /run/.containerenv ] || {
  echo "FATAL: refusing to run outside CI or a container (it adds users and sudoers)"; exit 1; }
SRC=$(cd "$(dirname "$0")/.." && pwd)
LX=/usr/local/libexec/claude-setup
T=$(mktemp -d); chmod 755 "$T"
SSHD_PID=
cleanup() { [ -n "$SSHD_PID" ] && kill "$SSHD_PID" 2>/dev/null; pkill -u w1; pkill -u w2; rm -rf "$T"; }
trap cleanup EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }

# --- setup (what step 3's sudo plan will do on the real host) ---
for u in ctl w1 w2 w3; do id "$u" >/dev/null 2>&1 || useradd -m -s /bin/bash "$u"; done
usermod -p '*' ctl   # no password, not locked: key login only
for u in w1 w2 w3; do runuser -u "$u" -- mkdir -p "/home/$u/claude-setup-public"; done
install -d -m 755 "$LX" /etc/claude-setup
install -m 755 "$SRC/worker-ctl" "$SRC/worker-launch" "$LX/"
# MUT=recycle: drop the start-time check in stop; 5a must FAIL
if [ "${MUT:-}" = recycle ]; then
  sed -i 's/if not r or (stat(r\[0\]) or (0, -1))\[1\] != r\[1\]:/if not r:/' "$LX/worker-launch"
  cmp -s "$SRC/worker-launch" "$LX/worker-launch" && { echo "FATAL: mutation not applied"; exit 1; }
  echo "MUTANT: recycle"
fi
printf '# workers ctl may drive\nw1\nw2\n' > /etc/claude-setup/workers.allow
chmod 644 /etc/claude-setup/workers.allow
echo "ctl ALL=(w1,w2) NOPASSWD: $LX/worker-launch" > /etc/sudoers.d/worker-ctl
chmod 440 /etc/sudoers.d/worker-ctl
visudo -cq || { echo "FATAL: sudoers"; exit 1; }
# fake claude: behaviour picked by a word in the prompt
cat > /usr/local/bin/claude <<'EOF'
#!/bin/bash
p=$(cat)
case "$p" in
  *SLEEP*) echo started >&2; sleep 300 ;;
  *EXIT7*) echo bad >&2; exit 7 ;;
  *BIGOUT*) head -c 300000 /dev/zero | tr '\0' x ;;
  *) echo "{\"result\":\"ok\",\"len\":${#p}}" ;;
esac
EOF
chmod 755 /usr/local/bin/claude

# ctl CMD [stdin-file]: run worker-ctl as ctl, as sshd would
ctl() { runuser -u ctl -- env SSH_ORIGINAL_COMMAND="$1" "$LX/worker-ctl" < "${2:-/dev/null}"; }
rc() { ctl "$@" >"$T/o" 2>"$T/e"; echo $?; }
echo "hi SLEEP" > "$T/sleep"; echo "hi" > "$T/ok"; echo "EXIT7" > "$T/exit7"; echo BIGOUT > "$T/big"
field() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$T/o" "$1"; }
waitdone() { for _ in $(seq 50); do ctl "result $1 $2" >"$T/o" 2>/dev/null; [ "$(field state)" != running ] && return 0; sleep 0.2; done; return 1; }
R=/home/w1/.local/state/claude-setup/routes

# --- 1. parsing: allow-list, bad verb, bad CARD ---
check "1a not in allow-list (w3)"   '[ "$(rc "start w3 5" "$T/ok")" = 2 ] && grep -q "not allowed" "$T/e"'
check "1b root refused"             '[ "$(rc "status root")" = 2 ]'
check "1c ctl itself refused"       '[ "$(rc "result ctl 5")" = 2 ]'
check "1d no command"               '[ "$(runuser -u ctl -- "$LX/worker-ctl" </dev/null >/dev/null 2>&1; echo $?)" = 2 ]'
for c in "exec w1 5" "id; bash" "status w1 && id" "start w1 5 x" "start  w1 5" "START w1 5" "status w1 " "sweep w1" "stop"; do
  check "1e bad verb/shape: '$c'" '[ "$(rc "$c")" = 2 ] && [ ! -s "$T/o" ]'
done
for c in "start w1 5a" "start w1 -1" "result w1 1234567890" "result w1 ../x" "stop w1 0x1"; do
  check "1f bad CARD: '$c'" '[ "$(rc "$c" "$T/ok")" = 2 ]'
done
check "1g as root refused"          '[ "$(SSH_ORIGINAL_COMMAND="status" "$LX/worker-ctl" >/dev/null 2>&1; echo $?)" = 2 ]'
chmod 666 /etc/claude-setup/workers.allow
check "1h writable allow-list"      '[ "$(rc "status w1")" = 1 ]'
chmod 644 /etc/claude-setup/workers.allow
check "1i launcher refuses root"    '[ "$("$LX/worker-launch" status >/dev/null 2>&1; echo $?)" = 2 ]'

# --- 2. start, result, 64 KB cap ---
check "2a start prints PID START"   '[ "$(rc "start w1 10" "$T/ok")" = 0 ] && grep -Eq "^[0-9]+ [0-9]+$" "$T/o"'
check "2b result done rc 0"         'waitdone w1 10 && [ "$(field state)" = done ] && [ "$(field rc)" = 0 ] && grep -q "result" "$T/o"'
check "2c files 0600, owned by w1"  '[ "$(stat -c "%a %U" "$R/10.prompt" "$R/10.out" "$R/10.rc" | sort -u)" = "600 w1" ] && [ "$(stat -c %a "$R")" = 700 ]'
check "2d ctl cannot read it"       '! runuser -u ctl -- cat "$R/10.prompt" 2>/dev/null'
head -c 65536 /dev/zero | tr '\0' a > "$T/64k"; head -c 65537 /dev/zero | tr '\0' a > "$T/64k1"
check "2e 64 KB exactly is taken"   '[ "$(rc "start w1 11" "$T/64k")" = 0 ] && waitdone w1 11 && [ "$(field out)" = "{\"result\":\"ok\",\"len\":65536}" ]'
check "2f 64 KB + 1 refused"        '[ "$(rc "start w1 12" "$T/64k1")" = 2 ] && grep -q "64 KB" "$T/e" && [ ! -e "$R/12.prompt" ]'
check "2g empty prompt refused"     '[ "$(rc "start w1 13" /dev/null)" = 2 ]'
check "2h exit code + err tail"     '[ "$(rc "start w1 14" "$T/exit7")" = 0 ] && waitdone w1 14 && [ "$(field rc)" = 7 ] && [ "$(field err_tail)" = bad ]'
check "2i out capped at 256 KB"     '[ "$(rc "start w1 15" "$T/big")" = 0 ] && waitdone w1 15 && [ "$(field out_truncated)" = True ] && [ "$(python3 -c "import json;print(len(json.load(open(\"$T/o\"))[\"out\"]))")" = 262144 ]'
check "2j result of unknown card"   '[ "$(rc "result w1 999")" = 0 ] && [ "$(field state)" = none ]'

# --- 3. per-user lock: two concurrent starts ---
ctl "start w1 20" "$T/sleep" >"$T/s1" 2>"$T/e1" & ctl "start w1 21" "$T/sleep" >"$T/s2" 2>"$T/e2" & wait
n_ok=$(cat "$T/s1" "$T/s2" | grep -Ec '^[0-9]+ [0-9]+$')
check "3a exactly one start wins"   '[ "$n_ok" = 1 ] && cat "$T/e1" "$T/e2" | grep -q busy'
check "3b third start still busy"   '[ "$(rc "start w1 22" "$T/ok")" = 3 ]'
check "3c other worker not blocked" '[ "$(rc "start w2 23" "$T/sleep")" = 0 ]'
LIVE=$(grep -l . "$T/s1" "$T/s2" | head -1); LIVE_PID=$(cut -d" " -f1 "$LIVE")
LIVE_CARD=20; [ "$LIVE" = "$T/s2" ] && LIVE_CARD=21
check "3d status shows running"     'ctl "status w1" > "$T/o" && grep -q "\"card\": $LIVE_CARD, \"pid\": $LIVE_PID, \"start\": [0-9]*, \"state\": \"running\"" "$T/o"'
check "3e status all = 2 lines"     '[ "$(ctl status | wc -l)" = 2 ]'

# --- 4. sweep: worker processes outside a live route ---
runuser -u w1 -- setsid sleep 301 </dev/null >/dev/null 2>&1 &
sleep 0.5; STRAY=$(pgrep -u w1 -f "sleep 301")
ctl sweep > "$T/sw"
check "4a stray listed"             'grep -q "^w1 $STRAY [0-9]* sleep$" "$T/sw"'
check "4b live route not listed"    '! grep -q "^w1 $LIVE_PID " "$T/sw" && ! grep -q "^w2 " "$T/sw"'

# --- 5. stop refuses a recycled pid ---
STRAY_ST=$(awk '{print $22}' "/proc/$STRAY/stat")
runuser -u w1 -- sh -c "echo '$STRAY $((STRAY_ST + 7))' > $R/30.pid"
check "5a other start time: gone"   '[ "$(rc "stop w1 30")" = 0 ] && grep -q "30 gone" "$T/o" && kill -0 "$STRAY"'
runuser -u w1 -- sh -c "echo '$STRAY $STRAY_ST' > $R/30.pid"
check "5b not a route: refused"     '[ "$(rc "stop w1 30")" = 2 ] && kill -0 "$STRAY"'
check "5c w2 cannot be hit via w1"  'W2PID=$(cut -d" " -f1 /home/w2/.local/state/claude-setup/routes/23.pid); [ "$(rc "stop w1 23")" = 0 ] && kill -0 "$W2PID"'
kill "$STRAY"

# --- 6. stop a live run, lock freed ---
check "6a stop live run"            '[ "$(rc "stop w1 $LIVE_CARD")" = 0 ] && grep -q "$LIVE_CARD stopped" "$T/o"'
check "6b whole session gone"       '! pgrep -u w1 -f "sleep 300" >/dev/null'
check "6c rc written after TERM"    'ctl "result w1 $LIVE_CARD" > "$T/o" && [ "$(field state)" = done ]'
check "6d lock free again"          '[ "$(rc "start w1 31" "$T/ok")" = 0 ] && waitdone w1 31'

# --- 7. result after a kill (SIGKILL: no rc) ---
check "7a start w1 40"              '[ "$(rc "start w1 40" "$T/sleep")" = 0 ]'
P40=$(cut -d" " -f1 "$T/o"); sleep 0.5
pkill -KILL -s "$P40"
check "7b state killed, rc null"    'waitdone w1 40 && [ "$(field state)" = killed ] && [ "$(field rc)" = None ] && [ "$(field err_tail)" = started ]'
check "7c lock freed by the kill"   '[ "$(rc "start w1 41" "$T/ok")" = 0 ]'
check "7d stop all of w2"           '[ "$(rc "stop w2")" = 0 ] && grep -q "23 stopped" "$T/o"'

# --- 7b. save (#630): runs the checkout's save script as the worker ---
check "7b1 save, no script: failed, rc 1" '[ "$(rc "save w1 60")" = 1 ] && grep -q "failed: no save script" "$T/o"'
S1=/home/w1/claude-setup-public/tools
runuser -u w1 -- mkdir -p "$S1"
printf '#!/bin/bash\necho "saved $1 $2"\n' > "$S1/save-worker-wip-run"; chmod 755 "$S1/save-worker-wip-run"; chown w1 "$S1/save-worker-wip-run"
check "7b2 save runs it as the worker: line, rc 0" '[ "$(rc "save w1 60")" = 0 ] && grep -qx "saved w1 60" "$T/o"'
check "7b3 save for a user not allowed: refused" '[ "$(rc "save w3 60")" = 2 ]'
# --- 7c. notice / notice-clear (#1227): the P0 notice file the hook reads ---
N=/home/w1/.local/state/claude-setup/p0-notice
check "7c1 notice w1 77: rc 0, JSON card 77" '[ "$(rc "notice w1 77")" = 0 ] && [ "$(python3 -c "import json;print(json.load(open(\"$N\"))[\"card\"])")" = 77 ]'
check "7c2 notice file owned by the worker" '[ "$(stat -c %U "$N")" = w1 ]'
check "7c3 notice-clear removes it" '[ "$(rc "notice-clear w1")" = 0 ] && [ ! -e "$N" ]'
check "7c4 notice for a user not allowed: refused" '[ "$(rc "notice w3 77")" = 2 ]'
check "7c5 notice with a bad card: refused" '[ "$(rc "notice w1 7x")" = 2 ] && [ "$(rc "notice w1")" = 2 ]'
check "7c6 notice-clear for a user not allowed: refused" '[ "$(rc "notice-clear w3")" = 2 ]'

# --- 8. forced-command abuse over real ssh ---
ssh-keygen -A >/dev/null; mkdir -p /run/sshd
[ -f /etc/pam.d/sshd ] && sed -i 's/^session\s*required\s*pam_loginuid.so/session optional pam_loginuid.so/' /etc/pam.d/sshd
ssh-keygen -q -t ed25519 -N "" -f "$T/key"
install -d -m 700 -o ctl -g ctl /home/ctl/.ssh
echo "restrict,no-pty,from=\"127.0.0.1\",command=\"$LX/worker-ctl\" $(cat "$T/key.pub")" > /home/ctl/.ssh/authorized_keys
chown ctl:ctl /home/ctl/.ssh/authorized_keys; chmod 600 /home/ctl/.ssh/authorized_keys
/usr/sbin/sshd -D -p 2222 -o ListenAddress=127.0.0.1 -o AllowTcpForwarding=yes -o PermitTTY=yes -o LogLevel=ERROR &
SSHD_PID=$!; sleep 1
S=(ssh -p 2222 -i "$T/key" -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 -o LogLevel=ERROR)
check "8a ssh status works"         '"${S[@]}" ctl@127.0.0.1 "status w1" | grep -q "\"user\": \"w1\""'
check "8b ssh start + result"       '"${S[@]}" ctl@127.0.0.1 "start w1 50" < "$T/ok" | grep -Eq "^[0-9]+ [0-9]+$"'
check "8c 'id; bash' refused"       'o=$("${S[@]}" ctl@127.0.0.1 "id; bash" 2>&1); [ $? = 2 ] && ! grep -q uid= <<<"$o"'
check "8d plain login refused"      'o=$("${S[@]}" ctl@127.0.0.1 2>&1 </dev/null); [ $? = 2 ] && ! grep -q uid= <<<"$o"'
check "8e -tt gets no pty"          'o=$("${S[@]}" -tt ctl@127.0.0.1 "status w1" 2>&1); grep -qi "pty allocation request failed" <<<"$o"'
echo pwn > "$T/pwn"
check "8f scp (sftp mode) refused"  '! timeout 20 scp -P 2222 -i "$T/key" -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "$T/pwn" ctl@127.0.0.1:/tmp/pwn1 2>/dev/null && [ ! -e /tmp/pwn1 ]'
check "8g scp -O refused"           '! timeout 20 scp -O -P 2222 -i "$T/key" -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "$T/pwn" ctl@127.0.0.1:/tmp/pwn2 2>/dev/null && [ ! -e /tmp/pwn2 ]'
check "8h -R forward refused"       '! timeout 20 "${S[@]}" -o ExitOnForwardFailure=yes -N -R 127.0.0.1:2299:127.0.0.1:2222 ctl@127.0.0.1 2>/dev/null'
"${S[@]}" -N -L 127.0.0.1:2298:127.0.0.1:2222 ctl@127.0.0.1 2>/dev/null & FWD=$!; sleep 1
check "8i -L forward refused"       '! timeout 5 bash -c "exec 3<>/dev/tcp/127.0.0.1/2298 && head -c 3 <&3" 2>/dev/null | grep -q SSH'
kill "$FWD" 2>/dev/null

echo "---- $pass passed, $fail failed"
[ "$fail" = 0 ]
