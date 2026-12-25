#!/usr/bin/env bash
# login-root-jobs-failed writes a level 1 jobs line to the master log
# of the user it runs as (#2920), and the installer sets User=.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
M=modules/monitoring/ssh-login-alert
f="$R/$M/login-root-jobs-failed.service"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
lg=$(grep -n '^ExecStart=/bin/sh -c .echo' "$f" | cut -d: -f1)
# shellcheck disable=SC2016 # literal $HOME on purpose
ml=$(grep -n '^ExecStart=-/bin/sh -c .exec "$HOME/claude-setup-public/tools/master-log" add jobs job.failed 1 ' "$f" | cut -d: -f1)
if [ -z "$lg" ] || [ -z "$ml" ] || [ "$ml" -le "$lg" ]; then
  echo "FAIL: need echo line then '-' master-log line"; exit 1
fi
# Fake home: HOME/claude-setup-public -> this repo.
mkdir -p "$T/home"; ln -s "$R" "$T/home/claude-setup-public"
cmd=$(sed -n "${ml}p" "$f" | sed 's/^ExecStart=-//')
HOME="$T/home" MASTER_LOG_DIR="$T/log" MASTER_LOG_JOURNAL=0 \
  eval "$cmd" || { echo "FAIL: command failed"; exit 1; }
ok=$(python3 -I -c 'import json,sys
r=[json.loads(l) for l in open(sys.argv[1])]
print(int(len(r)==1 and r[0]["part"]=="jobs" and r[0]["kind"]=="job.failed" and r[0]["level"]==1 and r[0]["subject"]=="login-root-jobs.service"))' "$T/log/master.jsonl")
if [ "$ok" = 1 ]; then echo "PASS unit line"; else echo "FAIL: bad line"; cat "$T/log/master.jsonl"; fail=1; fi
# Installer writes the User= drop-in.
U=$(id -un)
ROOT="$T/root" SYSTEMCTL=true sh "$R/$M/install-sshd-accepted-copy.sh" "$U" >/dev/null 2>&1
c="$T/root/etc/systemd/system/login-root-jobs-failed.service.d/user.conf"
if grep -qx "User=$U" "$c" 2>/dev/null; then echo "PASS drop-in"; else echo "FAIL: no User= drop-in"; fail=1; fi
exit $fail
