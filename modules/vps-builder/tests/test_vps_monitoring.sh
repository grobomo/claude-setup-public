#!/bin/sh
# Tests role vps_monitoring (#1254). Run as root in a THROWAWAY
# container (CI: almalinux:10, debian:12): it writes /etc and
# /usr/local files. Needs ansible-core. systemctl is a fake (no systemd).
# Deploys modules/monitoring/heartbeat/send-heartbeat.sh and
# send-heartbeat.timer, so CI selection reruns this on changes there.
# shellcheck disable=SC2016,SC2034,SC2086
if [ "$(id -u)" != 0 ] || { [ ! -f /.dockerenv ] && [ ! -f /run/.containerenv ]; }; then
  echo "run as root in a container"; exit 2
fi
HERE=$(cd "$(dirname "$0")/.." && pwd); ROLES=$HERE/roles
HB=$(cd "$HERE/../monitoring/heartbeat" && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 2
pass=0; fail=0
same() { [ "$(sha256sum < "$1")" = "$(sha256sum < "$2")" ]; }
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -15; fail=$((fail+1)); fi; }
id hbuser >/dev/null 2>&1 || useradd -m hbuser
mkdir -p /usr/local/bin; printf '#!/bin/sh\n' > "$T/gh"; chmod 755 "$T/gh"
cat > /usr/local/bin/systemctl <<EOF2
#!/bin/sh
echo "\$@" >> $T/systemctl.log
case "\$1" in
  is-enabled) [ -e $T/enabled ] ;;
  enable) touch $T/enabled ;;
esac
EOF2
chmod 755 /usr/local/bin/systemctl
cat > play.yml <<'EOF2'
- hosts: localhost
  connection: local
  gather_facts: false
  roles: [vps_monitoring]
EOF2
run() { out=$(PATH=/usr/local/bin:$PATH ANSIBLE_ROLES_PATH=$ROLES ANSIBLE_NOCOLOR=1 ansible-playbook -i localhost, play.yml -e vps_heartbeat_gh="$T/gh" "$@" 2>&1); rc=$?; }
V='-e vps_heartbeat_repo=own/fork -e vps_heartbeat_issue=7 -e vps_heartbeat_user=hbuser'
U=/etc/systemd/system

out=$(ANSIBLE_ROLES_PATH=$ROLES ANSIBLE_NOCOLOR=1 ansible-playbook -i localhost, play.yml --syntax-check 2>&1); rc=$?
check "0 syntax check" '[ $rc -eq 0 ]'

run
check "1 nothing set: role skips, no files" '[ $rc -eq 0 ] && [ ! -e /etc/claude-setup/heartbeat.env ] && [ ! -e $U/send-heartbeat.timer ]'
run -e vps_heartbeat_repo=own/fork -e vps_heartbeat_issue=7
check "1b no user: skips" '[ $rc -eq 0 ] && [ ! -e $U/send-heartbeat.timer ]'
run $V
check "2 apply: exit 0" '[ $rc -eq 0 ]'
check "3 sender: root 755, repo bytes" '[ "$(stat -c %a:%U /usr/local/libexec/claude-setup/send-heartbeat.sh)" = 755:root ] && same /usr/local/libexec/claude-setup/send-heartbeat.sh $HB/send-heartbeat.sh'
check "4 env file: values, 644 root" 'grep -qx HEARTBEAT_REPO=own/fork /etc/claude-setup/heartbeat.env && grep -qx HEARTBEAT_ISSUE=7 /etc/claude-setup/heartbeat.env && [ "$(stat -c %a:%U /etc/claude-setup/heartbeat.env)" = 644:root ]'
check "5 service: runs as the user, not root" 'grep -qx User=hbuser $U/send-heartbeat.service && grep -qx "ExecStart=/bin/sh /usr/local/libexec/claude-setup/send-heartbeat.sh" $U/send-heartbeat.service'
check "6 timer: repo bytes" 'same $U/send-heartbeat.timer $HB/send-heartbeat.timer'
check "7 reload + enable --now" 'grep -q daemon-reload systemctl.log && grep -qx "enable --now send-heartbeat.timer" systemctl.log'
check "8 no token in any file" '! grep -rqiE "token|ghp_" /etc/claude-setup/heartbeat.env $U/send-heartbeat.service'

: > systemctl.log
run $V
check "9 second run: nothing changed, no second enable" '[ $rc -eq 0 ] && echo "$out" | grep -qE "changed=0 .*failed=0" && ! grep -q "^enable" systemctl.log'

echo x >> /usr/local/libexec/claude-setup/send-heartbeat.sh; echo "User=root" >> $U/send-heartbeat.service
run $V
check "10 drift fixed: script and unit" '[ $rc -eq 0 ] && same /usr/local/libexec/claude-setup/send-heartbeat.sh $HB/send-heartbeat.sh && ! grep -qx User=root $U/send-heartbeat.service'

for bad in '-e vps_heartbeat_repo=a/b;rm' '-e vps_heartbeat_repo=nosl' '-e vps_heartbeat_issue=0' '-e vps_heartbeat_issue=7x' '-e vps_heartbeat_user=root' '-e vps_heartbeat_user=Bad'; do
  run $V $bad
  check "11 refused: $bad" '[ $rc -ne 0 ] && echo "$out" | grep -q "monitoring: bad"'
done
run $V -e vps_heartbeat_gh=/nonexistent/gh
check "12 gh missing: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "install GitHub CLI"'
run $V -e vps_heartbeat_user=nosuchuser
check "13 unknown account: refused" '[ $rc -ne 0 ]'

rm -rf "$T"
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
