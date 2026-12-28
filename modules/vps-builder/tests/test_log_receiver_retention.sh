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
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
