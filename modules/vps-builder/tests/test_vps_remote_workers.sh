#!/bin/sh
# Tests role vps_remote_workers (#319). Run as root in a THROWAWAY
# container (CI: almalinux:10, debian:12): it adds users, a
# sudoers file and packages. Needs ansible-core and sudo (visudo).
# No systemd in the container: loginctl/systemctl are fakes.
# Deploys modules/remote-workers/worker-ctl and worker-launch and the
# two login scripts of modules/claude/second-claude-user, so CI job
# selection (tools/select-ci-jobs) reruns this on changes there.
# shellcheck disable=SC2016,SC2034
if [ "$(id -u)" != 0 ] || { [ ! -f /.dockerenv ] && [ ! -f /run/.containerenv ]; }; then
  echo "run as root in a container"; exit 2
fi
HERE=$(cd "$(dirname "$0")/.." && pwd); ROLES=$HERE/roles
RW=$(cd "$HERE/../remote-workers" && pwd)
SC=$(cd "$HERE/../claude/second-claude-user" && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 2
pass=0; fail=0
# same FILE1 FILE2: identical bytes (no cmp in slim images)
same() { [ "$(sha256sum < "$1")" = "$(sha256sum < "$2")" ]; }
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -15; fail=$((fail+1)); fi; }
getent group wheel >/dev/null || groupadd -r wheel
mkdir -p /usr/local/bin /var/lib/systemd/linger
cat > /usr/local/bin/loginctl <<'EOF'
#!/bin/sh
[ "$1" = enable-linger ] && touch "/var/lib/systemd/linger/$2"
EOF
printf '#!/bin/sh\necho "$@" >> %s/systemctl.log\n' "$T" > /usr/local/bin/systemctl
chmod 755 /usr/local/bin/loginctl /usr/local/bin/systemctl
KEY="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAITESTKEYONLYxxxxxxxxxxxxxxxxxxxxxxxxxxxxx test"
echo "$KEY" > key.pub; echo "not a key" > bad.pub
cat > play.yml <<'EOF'
- hosts: localhost
  connection: local
  gather_facts: false
  roles: [vps_remote_workers]
EOF
# run EXTRA-VARS...: plays the role on this container
run() { out=$(PATH=/usr/local/bin:$PATH ANSIBLE_ROLES_PATH=$ROLES ANSIBLE_NOCOLOR=1 ansible-playbook -i localhost, play.yml -e vps_deploy_from=203.0.113.5 "$@" 2>&1); rc=$?; }
W='{"vps_remote_workers":["wk1"]}'
LX=/usr/local/libexec/claude-setup
AK=/home/ctl/.ssh/authorized_keys

run -e "$W"
check "1 no key: role skips, no accounts" '[ $rc -eq 0 ] && ! id ctl >/dev/null 2>&1 && ! id wk1 >/dev/null 2>&1'
run -e vps_worker_ctl_pubkey_file="$T/key.pub"
check "1b no workers: role skips" '[ $rc -eq 0 ] && ! id ctl >/dev/null 2>&1'
# Dry run on a fresh host: no users yet, so no UIDs (#319 CI run)
# apt check mode needs python3-apt (not in CI's debian image).
if command -v apt-get >/dev/null &&
   ! python3 -c 'import apt' 2>/dev/null; then
  echo "SKIP  1c: apt host without python3-apt"
else
run -e "$W" -e vps_worker_ctl_pubkey_file="$T/key.pub" --check
check "1c check mode, fresh host: exit 0, no accounts" '[ $rc -eq 0 ] && ! id ctl >/dev/null 2>&1 && ! id wk1 >/dev/null 2>&1'
fi

run -e "$W" -e vps_worker_ctl_pubkey_file="$T/key.pub"
check "2 apply: exit 0, accounts made" '[ $rc -eq 0 ] && id wk1 >/dev/null && id ctl >/dev/null'
check "3 worker: own group only, locked, home 700" '[ "$(id -nG wk1)" = wk1 ] && passwd -S wk1 | grep -qE "^wk1 (L|LK) " && [ "$(stat -c %a:%U /home/wk1)" = 700:wk1 ]'
check "4 ctl: own group only, locked" '[ "$(id -nG ctl)" = ctl ] && passwd -S ctl | grep -qE "^ctl (L|LK) "'
check "5 linger on" '[ -e /var/lib/systemd/linger/wk1 ]'
check "6 packages" 'command -v git >/dev/null && command -v tmux >/dev/null && command -v setfacl >/dev/null && command -v tar >/dev/null'
# 6b EPEL lint tools (#880): EL only, same repo setup as the builder
if command -v dnf >/dev/null; then
check "6b shellcheck (EPEL), gpgcheck=1, countme=0" 'rpm -q ShellCheck >/dev/null && command -v shellcheck >/dev/null && grep -q "^gpgcheck=1" /etc/yum.repos.d/epel.repo && ! grep -q "^countme=1" /etc/yum.repos.d/epel.repo'
else
check "6b non-EL: EPEL skipped" '! command -v shellcheck >/dev/null'
fi
check "6c podman installed, worker has subuid and subgid range (#3633)" 'command -v podman >/dev/null && grep -q "^wk1:" /etc/subuid && grep -q "^wk1:" /etc/subgid'
check "7 scripts: root 755, repo bytes" '[ "$(stat -c %a:%U $LX/worker-ctl)" = 755:root ] && same $LX/worker-ctl $RW/worker-ctl && same $LX/worker-launch $RW/worker-launch'
check "7b login scripts: root 755, repo bytes" '[ "$(stat -c %a:%U $LX/login-github-with-token.sh)" = 755:root ] && same $LX/login-github-with-token.sh $SC/login-github-with-token.sh && same $LX/login-claude-with-setup-token.sh $SC/login-claude-with-setup-token.sh'
check "8 allow-list = workers" '[ "$(cat /etc/claude-setup/workers.allow)" = wk1 ] && [ "$(stat -c %a:%U /etc/claude-setup/workers.allow)" = 644:root ]'
check "9 sudoers: one rule, 440, valid" '[ "$(cat /etc/sudoers.d/worker-ctl)" = "ctl ALL=(wk1) NOPASSWD: $LX/worker-launch" ] && [ "$(stat -c %a /etc/sudoers.d/worker-ctl)" = 440 ] && visudo -cf /etc/sudoers.d/worker-ctl >/dev/null'
S=/etc/systemd/system/user-$(id -u wk1).slice.d/50-claude-worker.conf
check "10 slice limits + daemon-reload" 'grep -qx MemoryHigh=450M $S && grep -qx MemoryMax=600M $S && grep -q daemon-reload systemctl.log'
check "11 ctl key: forced command, from=, 600" '[ "$(cat $AK)" = "restrict,no-pty,from=\"203.0.113.5\",command=\"$LX/worker-ctl\" $KEY" ] && [ "$(stat -c %a:%U $AK)" = 600:ctl ]'

run -e "$W" -e vps_worker_ctl_pubkey_file="$T/key.pub"
check "12 second run: nothing changed" '[ $rc -eq 0 ] && echo "$out" | grep -qE "changed=0 .*failed=0"'

usermod -aG wheel wk1; echo "ssh-rsa AAAAextra intruder" >> $AK
echo root >> /etc/claude-setup/workers.allow; echo x >> $LX/worker-ctl; echo x >> $LX/login-github-with-token.sh
run -e "$W" -e vps_worker_ctl_pubkey_file="$T/key.pub"
check "13 drift fixed: wheel, key, allow, script" '[ $rc -eq 0 ] && ! id -nG wk1 | grep -qw wheel && ! grep -q intruder $AK && [ "$(cat /etc/claude-setup/workers.allow)" = wk1 ] && same $LX/worker-ctl $RW/worker-ctl && same $LX/login-github-with-token.sh $SC/login-github-with-token.sh'

run -e '{"vps_remote_workers":["wk1","wk2"]}' -e vps_worker_ctl_pubkey_file="$T/key.pub"
check "14 two workers: one sudoers rule" '[ $rc -eq 0 ] && grep -q "^ctl ALL=(wk1,wk2) NOPASSWD:" /etc/sudoers.d/worker-ctl'

for bad in '["root"]' '["ctl"]' '["Bad"]' '["wk1","wk1"]' '["deploy"]'; do
  run -e "{\"vps_remote_workers\":$bad}" -e vps_worker_ctl_pubkey_file="$T/key.pub"
  check "15 refused: workers $bad" '[ $rc -ne 0 ] && echo "$out" | grep -q "remote workers: bad"'
done
run -e "$W" -e vps_worker_ctl_pubkey_file="$T/key.pub" -e vps_deploy_from=
check "16 no from= address: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "remote workers: bad"'
run -e "$W" -e vps_worker_ctl_pubkey_file="$T/key.pub" -e vps_worker_memory_max=lots
check "17 bad memory size: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "remote workers: bad"'
run -e "$W" -e vps_worker_ctl_pubkey_file="$T/bad.pub"
check "18 key file not a key: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "is not a public key"'

rm -rf "$T"
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
