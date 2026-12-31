#!/usr/bin/env bash
# #4411 (pin of #1199): run the set-up guide's 5b and 5c boxes the way
# a customer does: as the login the quickstart's step 7b makes, with a
# sudo password typed at a terminal (a pty), and no NOPASSWD rule.
# In a rootless almalinux:10 podman container: run the 7b boxes as root
# (LOGIN -> qs7b; passwd answered through the pty), copy this repo's
# builder to where box 5a puts its download, then run the 5b and 5c
# boxes word for word as that login, typing the password at each sudo
# and BECOME prompt. The dry run is limited to the roles a plain
# container can check by the env var ANSIBLE_RUN_TAGS (box text kept).
# Pass only on failed=0 in ~/vb/dry-run.log. No rootless podman: says
# so and exits 0. tests/test_set_up_new_vps_local_run.sh (root, no
# sudo) stays as it is.
set -u
D=$(cd "$(dirname "$0")/../../.." && pwd)
G=$D/wiki/howto/set-up-new-vps.md
Q=$D/wiki/howto/customer-quickstart.md
podman info >/dev/null 2>&1 \
  || { echo "ok (skipped: needs rootless podman)"; exit 0; }
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT; chmod 755 "$W"
# box NAME: the indented lines of the first box in a guide section
box() { awk -v h="$2" 'index($0,h)==1{s=1;next} /^### /{s=0}
  s&&/^    /{b=1;sub(/^    /,"");print;next} s&&b&&NF{exit}' "$G" >"$W/$1.sh"; }
box b5b '### 5b.'; box b5c '### 5c.'
# 7b: every fenced box between "### Step 7b" and "### Step 8", LOGIN -> qs7b
awk '/^### Step 7b/{s=1;next} /^### Step 8/{s=0} s&&/^```$/{f=!f;next} s&&f' "$Q" \
  | sed 's/^N=LOGIN$/N=qs7b/' >"$W/b7b.sh"
for f in b5b b5c b7b; do
  [ -s "$W/$f.sh" ] || { echo "FAIL no $f box in the guide"; exit 1; }
done
grep -q 'ask-become-pass' "$W/b5c.sh" || echo "note: 5c box has no --ask-become-pass"
cat >"$W/pty-run.py" <<'PY'
import os, pty, re, sys, select
# usage: pty-run.py PASSWORD CMD...  (runs CMD on a pty, types PASSWORD
# at each password prompt, prints the output and the prompt count)
pw, cmd = sys.argv[1], sys.argv[2:]
pat = re.compile(rb"(\[sudo\] password for \S+:|BECOME password[^:\n]*:|(?:New|Retype new) password:)")
pid, fd = pty.fork()
if pid == 0:
    os.execvp(cmd[0], cmd)
buf, n = b"", 0
while True:
    r, _, _ = select.select([fd], [], [], 600)
    if not r:
        break
    try:
        d = os.read(fd, 4096)
    except OSError:
        break
    if not d:
        break
    os.write(1, d)
    buf += d
    m = pat.search(buf)
    if m:
        os.write(fd, pw.encode() + b"\n"); n += 1; buf = buf[m.end():]
_, st = os.waitpid(pid, 0)
print("\nPTY-PASSWORDS-TYPED: %d" % n)
sys.exit(os.waitstatus_to_exitcode(st))
PY
cat >"$W/inner.sh" <<'IN'
set -u
PW=pw$(head -c 6 /dev/urandom | od -An -tx1 | tr -d ' \n')
dnf -y -q install python3 sudo passwd shadow-utils util-linux >/dev/null 2>&1 || { echo "FAIL dnf base"; exit 1; }
mkdir -p /root/.ssh; echo "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAItest k" >/root/.ssh/authorized_keys
P="python3 /w/pty-run.py $PW"
echo "== 7b as root"
$P bash /w/b7b.sh || { echo "FAIL 7b boxes"; exit 1; }
id -nG qs7b | grep -qw wheel || { echo "FAIL qs7b not in wheel"; exit 1; }
cat /etc/sudoers /etc/sudoers.d/* 2>/dev/null | grep -v "^ *#" | grep -q NOPASSWD && { echo "FAIL NOPASSWD present"; exit 1; }
# 5a: the builder where the guide's download lands
mkdir -p /home/qs7b/vb/x/modules
cp -r /repo/modules/vps-builder /home/qs7b/vb/x/modules/
chown -R qs7b:qs7b /home/qs7b/vb
# never cache the password (not NOPASSWD): every sudo must ask
echo 'Defaults timestamp_timeout=0' >/etc/sudoers.d/zz-test-ask
chmod 440 /etc/sudoers.d/zz-test-ask
visudo -c >/dev/null || { echo "FAIL sudoers"; exit 1; }
E="export ANSIBLE_RUN_TAGS=updates,admin_user,claude_ro,remote_workers,monitoring"
echo "== sudo -n must refuse (no NOPASSWD)"
su -l qs7b -c 'sudo -n true' 2>/dev/null && { echo "FAIL sudo -n worked"; exit 1; }
for s in b5b b5c; do
  echo "== $s as qs7b"
  # drop sudo's cached password: each box must ask for it itself
  rm -rf /run/sudo/ts/qs7b
  $P su --pty -l qs7b -c "$E; bash /w/$s.sh" >/w/$s.out 2>&1; echo "rc=$?"
  tail -5 /w/$s.out
  grep -q 'PTY-PASSWORDS-TYPED: [1-9]' /w/$s.out || { head -c 3000 /w/$s.out; echo "FAIL $s: no password typed"; exit 1; }
done
L=/home/qs7b/vb/dry-run.log
r=$(grep -A1 'PLAY RECAP' $L | tail -1)
case $r in *"failed=0 "*) ;; *) grep -B3 -A6 -E 'fatal:|ERROR' $L | head -30
  echo "FAIL 5c recap: ${r:-none}"; exit 1;; esac
grep -q 'unreachable=[1-9]' $L && { echo "FAIL unreachable"; exit 1; }
echo ok
IN
chmod -R a+rX "$W"
timeout 550 podman run --rm -v "$D:/repo:ro,Z" -v "$W:/w:Z" \
  docker.io/library/almalinux:10 bash /w/inner.sh
