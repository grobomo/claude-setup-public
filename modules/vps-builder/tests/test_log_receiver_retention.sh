#!/bin/sh
# Static test (#3825, pin of #1199): the vps_log_receiver role
# installs a daily rule that deletes received console-runner logs
# under /var/log/remote older than vps_log_retention_days, and that
# default equals the smallest retention_days of the consent
# profiles. No root, no ansible needed; needs python3 + PyYAML.
SRC=$(cd "$(dirname "$0")/../../.." && pwd)
R=$SRC/modules/vps-builder/roles/vps_log_receiver
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
out=$(python3 -I - "$R" "$SRC/wiki/legal/consent-profiles" <<'P'
import sys, glob, json, yaml
r, prof = sys.argv[1:3]
d = yaml.safe_load(open(r + "/defaults/main.yml"))
t = yaml.safe_load(open(r + "/tasks/main.yml"))
days = d.get("vps_log_retention_days")
vals = [json.load(open(f))["retention_days"] for f in glob.glob(prof + "/*.json")]
print("DEFAULT_OK" if vals and days == min(vals) else "DEFAULT_BAD %r %r" % (days, vals))
c = [x["ansible.builtin.cron"] for x in t if "ansible.builtin.cron" in x]
j = " ".join(str(c[0].get("job", "")).split()) if c else ""
print("DAILY_OK" if c and c[0].get("special_time") == "daily" else "DAILY_BAD")
need = ["find /var/log/remote", "-name 'console-runner*'",
        "-mtime +{{ vps_log_retention_days }}", "-delete"]
print("JOB_OK" if all(n in j for n in need) else "JOB_BAD " + j)
P
)
echo "$out"
check "1 default equals smallest profile retention_days" 'echo "$out" | grep -qx DEFAULT_OK'
check "2 rule runs daily" 'echo "$out" | grep -qx DAILY_OK'
check "3 rule deletes console-runner files older than the default" 'echo "$out" | grep -qx JOB_OK'
# Rotation stanza (#4752): static keys, then a real logrotate -f run.
T=$R/templates/vps-log-remote.j2
check "4 stanza has daily, dateext, rotate and maxage from the retention var" \
  'for k in daily dateext missingok notifempty "rotate {{ vps_log_retention_days }}" "maxage {{ vps_log_retention_days }}" "systemctl kill -s HUP rsyslog.service" "/var/log/remote/\*/console-runner\*.log"; do grep -qF -- "$k" "$T" || grep -qE -- "$k" "$T" || exit 1; done'
check "5 task installs it to /etc/logrotate.d/vps-log-remote, root, 0644, behind the switch" \
  'python3 -I -c "
import sys, yaml
t = yaml.safe_load(open(sys.argv[1]))
x = [y for y in t if \"ansible.builtin.template\" in y]
m = x[0][\"ansible.builtin.template\"] if x else {}
ok = (m.get(\"dest\") == \"/etc/logrotate.d/vps-log-remote\" and m.get(\"owner\") == \"root\" and m.get(\"mode\") == \"0644\" and \"vps_log_retention_cron\" in x[0].get(\"when\", \"\") and \"ansible_check_mode\" in x[0][\"when\"])
sys.exit(0 if ok else 1)" "$R/tasks/main.yml"'
if command -v logrotate >/dev/null 2>&1; then
  W=$(mktemp -d); trap 'rm -rf "$W"' EXIT; mkdir -p "$W/remote/host1"
  sed -e "s#/var/log/remote#$W/remote#" -e 's#{{ vps_log_retention_days }}#30#' \
      -e '/systemctl kill/d' -e '/postrotate/d' -e '/endscript/d' "$T" > "$W/conf"
  chmod 0644 "$W/conf"
  echo "old line" > "$W/remote/host1/console-runner.log"
  logrotate -f -s "$W/state" "$W/conf" >"$W/out" 2>&1
  check "6 logrotate -f leaves one dated file and an empty live file" \
    '[ "$(find "$W/remote/host1" -name "console-runner.log-[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]" | wc -l)" = 1 ] && [ ! -s "$W/remote/host1/console-runner.log" ] && [ "$(cat "$W"/remote/host1/console-runner.log-*)" = "old line" ]'
else
  echo "SKIP  6 logrotate is not installed"
fi
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
