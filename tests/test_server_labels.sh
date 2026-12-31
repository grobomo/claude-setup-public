#!/bin/bash
# shellcheck disable=SC2016,SC1091  # eval strings; header
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4675: servers are named (vps1, vps2), never "remote host",
# "remote server", "this server" or "second server", in the app
# rows and the disk card title. S=serve-comms-app.py and
# M=check-disk-usage.py override the files (mutation checks).
cd "$(dirname "$0")/.." || exit 1
S=${S:-modules/comms-app/serve-comms-app.py}
M=${M:-modules/monitoring/disk-monitor/check-disk-usage.py}
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1))
  else echo "FAIL  $1"; fail=$((fail+1)); fi; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/state/host-stats"
echo '{"time":1,"cpu":1}' >"$T/state/host-stats/VPS2.json"
rows() {
  HOME=$T STATE_DIR=$T/state python3 -I -c '
import importlib.util,sys,json
s=importlib.util.spec_from_file_location("a",sys.argv[1])
m=importlib.util.module_from_spec(s);s.loader.exec_module(m)
print(json.dumps(m.stat_rows(now=2)))' "$S"; }
# shellcheck disable=SC2034  # read by eval
ui='"[^"]*(remote (host|server)|this server|second server)[^"]*"'
check "L1 no old label string in the app rows code" \
  '! sed -n "/^def stat_rows/,/^def /p" "$S" | grep -qiE "$ui"'
# shellcheck disable=SC2034  # read by eval
R=$(rows)
check "L2 rows default to vps1 and vps2" \
  '[[ $R == *"\"k\": \"vps1\""*"\"k\": \"vps2\""* ]]'
# shellcheck disable=SC2034  # read by eval
R=$(SERVER_LABEL=alpha rows)
check "L3 label from SERVER_LABEL" '[[ $R == *"\"k\": \"alpha\""* ]]'
mkdir -p "$T/.config/claude-setup"
echo beta >"$T/.config/claude-setup/server-label"
# shellcheck disable=SC2034  # read by eval
R=$(rows)
check "L4 label from the untracked config file" \
  '[[ $R == *"\"k\": \"beta\""* ]]'
rm "$T/.config/claude-setup/server-label"
title() {
  HOME=$T python3 -I -c '
import importlib.util,sys
s=importlib.util.spec_from_file_location("d",sys.argv[1])
m=importlib.util.module_from_spec(s);s.loader.exec_module(m)
m.top_dirs=lambda p:[];m.log_archive_size=lambda:"0"
m.deleted_holders=lambda:[]
m.run_card=lambda t,b,l:print(t)
class A: path="/";warn=70;urgent=85;critical=95;rearm=60
m.post_card(1,88,A(),"flat")' "$M"; }
check "L5 disk card title names vps1" '[[ $(title) == *"vps1 disk at 88%" ]]'
check "L6 remote disk alarm names the host label" \
  'grep -q "f\"{label} DISK" tools/worker-alarm'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
