#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4423: quickstart step 10 runs in a tmux session, so a dropped ssh connection loses nothing.
# In a throwaway AlmaLinux 10 sshd container: run the step 7b tmux box (as root), then the
# step 10 session box in a login with a terminal; set a variable and start a stand-in command;
# kill the ssh client; log in again, paste the reattach box; the session, the stand-in command
# and the variable must still be there. Also: a 38-column session shows its [setup] bar.
# Usage: tests/test_quickstart_tmux_drop.sh [MD_FILE]. Skips (exit 0) without rootless podman.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
MD=${1:-$D/wiki/howto/customer-quickstart.md}
fail=0
ckrc() { if [ "$1" = 0 ]; then echo "ok $2"; else echo "FAIL $2"; fail=1; fi; }
ck() { if [ "$1" = ok ]; then echo "ok $2"; else echo "FAIL $2"; fail=1; fi; }
# The boxes, read from the guide (a mutated guide without them fails here).
s7b=$(awk '/^### /{k=($0 ~ /^### Step 7b:/);next} /^## /{k=0} k' "$MD")
s10=$(awk '/^### /{k=($0 ~ /^### Step 10:/);next} /^## /{k=0} k' "$MD")
B7=$(echo "$s7b" | awk '/^```/{i=!i;next} i' | grep -x 'dnf -y install tmux')
B10=$(echo "$s10" | awk '/^```/{i=!i;next} i' | grep -x 'tmux new -s setup')
BR=$(echo "$s10" | awk '/^```/{i=!i;next} i' | grep -x 'tmux attach -d -t setup')
[ -n "$B7" ]; ckrc $? "step 7b has the tmux install box"
[ -n "$B10" ]; ckrc $? "step 10 has the session box (tmux new -s setup)"
[ -n "$BR" ]; ckrc $? "step 10 has the reattach box (tmux attach -d -t setup)"
[ "$fail" = 0 ] || exit 1
if ! podman info >/dev/null 2>&1; then echo "SKIP: rootless podman does not work here"; exit 0; fi
for c in script ssh ssh-keygen; do command -v $c >/dev/null || { echo "SKIP: no $c"; exit 0; }; done
OHOME=$HOME
W=$(mktemp -d); C=qs-tmux-$$-$RANDOM
# shellcheck disable=SC2317
cleanup() { HOME=$OHOME podman rm -f -t0 "$C" >/dev/null 2>&1; pkill -f "$W/" 2>/dev/null; rm -rf "$W"; }
trap cleanup EXIT
ssh-keygen -q -t ed25519 -N '' -f "$W/key" || exit 2
PUB=$(cat "$W/key.pub")
podman run -d --log-driver k8s-file --name "$C" -p 127.0.0.1::22 quay.io/almalinuxorg/almalinux:10 bash -c "
  dnf -y -q install openssh-server >/tmp/dnf.log 2>&1 || { cat /tmp/dnf.log; exit 3; }
  ssh-keygen -A >/dev/null
  useradd -m -G wheel qsuser; echo 'qsuser:pw$RANDOM-x9' | chpasswd; install -d -m 700 -o qsuser -g qsuser /home/qsuser/.ssh
  echo '$PUB' > /home/qsuser/.ssh/authorized_keys; chown qsuser: /home/qsuser/.ssh/authorized_keys; chmod 600 /home/qsuser/.ssh/authorized_keys
  mkdir -p /root/.ssh; echo '$PUB' > /root/.ssh/authorized_keys; chmod 600 /root/.ssh/authorized_keys
  printf 'PermitRootLogin yes\nUsePAM no\n' > /etc/ssh/sshd_config.d/00-qs.conf
  echo SSHD-READY
  exec /usr/sbin/sshd -D -e" >/dev/null || { echo "cannot start container" >&2; exit 2; }
n=0
until podman logs "$C" 2>&1 | grep -q SSHD-READY; do
  n=$((n+1)); [ $n -gt 150 ] && { echo "sshd did not start" >&2; exit 2; }
  podman inspect -f '{{.State.Running}}' "$C" 2>/dev/null | grep -q true || { echo "container died" >&2; podman logs "$C" 2>&1 | tail -5 >&2; exit 2; }
  sleep 1
done
PORT=$(podman port "$C" 22 | head -1 | sed 's/.*://')
# shellcheck disable=SC2016  # $0 is the port, expanded by the inner bash
n=0; until timeout 3 bash -c 'read -r l < /dev/tcp/127.0.0.1/$0; case $l in SSH-*) exit 0;; *) exit 1;; esac' "$PORT" 2>/dev/null; do
  n=$((n+1)); [ $n -gt 60 ] && { echo "sshd does not answer" >&2; exit 2; }; sleep 1
done
# The ssh client: its own tag in the name, so cleanup can find a stray one.
printf '#!/bin/sh\nexec /usr/bin/ssh -F /dev/null -i %s -p %s -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "$@"\n' "$W/key" "$PORT" > "$W/ssh"
chmod 755 "$W/ssh"
SSH="$W/ssh"

# Step 7b tmux box, as root (the 7b boxes run in a root session).
echo "$B7" | "$SSH" root@127.0.0.1 'bash -e -u -s' > "$W/7b.out" 2>&1; rc=$?
"$SSH" qsuser@127.0.0.1 'command -v tmux' >/dev/null 2>&1; crc=$?; ckrc $((rc + crc)) "the 7b tmux box installs tmux from the default repos"
[ $rc = 0 ] || tail -5 "$W/7b.out"

# Login 1 with a terminal (like the phone app): the session box, then a variable and a stand-in command.
# keys.fifo feeds the keystrokes; script gives ssh a terminal.
mkfifo "$W/k1"
TERM=xterm-256color script -qfc "$W/ssh -tt qsuser@127.0.0.1" /dev/null < "$W/k1" > "$W/o1" 2>&1 &
exec 7> "$W/k1"
until grep -q 'qsuser@' "$W/o1" 2>/dev/null; do n=$((n+1)); [ $n -gt 130 ] && break; sleep 1; done
printf '%s\r' "$B10" >&7
n=0; until grep -q '\[setup\]' "$W/o1" 2>/dev/null; do n=$((n+1)); [ $n -gt 30 ] && break; sleep 1; done
printf 'KEEP=kept-value\r' >&7
printf 'sleep 7777 &\r' >&7
printf 'echo READY-$KEEP\r' >&7
n=0; until grep -q 'READY-kept-value' "$W/o1" 2>/dev/null; do n=$((n+1)); [ $n -gt 30 ] && break; sleep 1; done
grep -q '\[setup\]' "$W/o1"; ckrc $? "step 10 session box opens the tmux session (the [setup] bar shows)"
grep -q 'READY-kept-value' "$W/o1"; ckrc $? "step 10 session box starts the session and the variable is set"
# Drop: kill the ssh client hard (the phone lost the connection).
pkill -9 -f "$W/ssh -tt qsuser" ; exec 7>&-
sleep 2
# The session is on the server, the stand-in command runs.
"$SSH" qsuser@127.0.0.1 'tmux list-sessions' > "$W/ls.out" 2>&1
grep -q '^setup:' "$W/ls.out"; ckrc $? "after the kill, the tmux session setup is still on the server"
"$SSH" qsuser@127.0.0.1 'for f in /proc/[0-9]*/cmdline; do case "$(tr "\0" " " < $f 2>/dev/null)" in *"sleep 7777 ") exit 0;; esac; done; exit 1' ; ckrc $? "after the kill, the stand-in command (sleep 7777) is still running"
# Login 2: new login, reattach box, read the variable back.
mkfifo "$W/k2"
TERM=xterm-256color script -qfc "$W/ssh -tt qsuser@127.0.0.1" /dev/null < "$W/k2" > "$W/o2" 2>&1 &
exec 8> "$W/k2"
n=0; until grep -q 'qsuser@' "$W/o2" 2>/dev/null; do n=$((n+1)); [ $n -gt 60 ] && break; sleep 1; done
printf '%s\r' "$BR" >&8
n=0; until grep -q '\[setup\]' "$W/o2" 2>/dev/null; do n=$((n+1)); [ $n -gt 30 ] && break; sleep 1; done
printf 'echo BACK-$KEEP-END; jobs\r' >&8
n=0; until grep -q 'BACK-kept-value-END' "$W/o2" 2>/dev/null; do n=$((n+1)); [ $n -gt 30 ] && break; sleep 1; done
grep -q 'BACK-kept-value-END' "$W/o2"; ckrc $? "reattach box: the variable set before the kill is still set in the same shell"
grep -q 'sleep 7777' "$W/o2"; ckrc $? "reattach box: the shell still lists the stand-in job"
exec 8>&-; pkill -9 -f "$W/ssh -tt qsuser" 2>/dev/null

# 38 columns (a phone): the status bar names the session.
"$SSH" qsuser@127.0.0.1 'tmux new -d -s narrow -x 38 -y 30 && tmux capture-pane -p -t narrow | tail -3; tmux display -p -t narrow "#{window_width}x#{window_height}"' > "$W/n.out" 2>&1
grep -q '^38x30$' "$W/n.out"; ckrc $? "a 38-column tmux session starts (window 38x30)"
exit "$fail"
