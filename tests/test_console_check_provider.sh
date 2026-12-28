#!/usr/bin/env bash
# #3650: check_provider.py accepts the shipped fake-console profile and
# names each problem in a bad one.
# Usage: bash tests/test_console_check_provider.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
M=$D/modules/console-runner
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ck() { # name want-exit want-text file
  out=$(python3 -I "$M/check_provider.py" "$4" 2>&1); rc=$?
  if [ "$rc" = "$2" ] && printf '%s' "$out" | grep -qF -- "$3"; then
    echo "ok   $1"
  else echo "FAIL $1  rc=$rc out=$out"; fails=$((fails+1)); fi
}
# mut NAME PY-EXPR-on-p : write a changed copy of the shipped profile
mut() {
  python3 -I - "$M/providers/fake-console.json" "$T/$1.json" "$2" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
exec(sys.argv[3])
json.dump(p, open(sys.argv[2], "w"))
PY
}
ck "shipped profile is clean" 0 ": ok" "$M/providers/fake-console.json"
mut nokey 'del p["deny_labels"]';           ck "missing key" 1 "missing key: deny_labels" "$T/nokey.json"
mut noend 'p["allow_pages"]=["{base}/servers/{server_id}"]'; ck "no end anchor" 1 "must end with \$" "$T/noend.json"
mut ph 'p["server_url"]="{base}/s/{evil}"'; ck "unknown placeholder" 1 "unknown placeholder {evil}" "$T/ph.json"
mut rx 'p["net_allow"]=["{base}/(x"]';      ck "bad regex" 1 "not a regex" "$T/rx.json"
mut nobase 'p["net_allow"]=["http://other/x"]'; ck "not under base" 1 "must start with {base}" "$T/nobase.json"
mut deny 'p["deny_labels"]=[]';             ck "empty deny list" 1 "deny_labels" "$T/deny.json"
mut tk 'p["target_keys"]=["server_id","color"]'; ck "bad target key" 1 "target_keys" "$T/tk.json"
mut ssh 'p["add_ssh_key"]={"label":"x"}';   ck "no ssh field" 1 "add_ssh_key.field" "$T/ssh.json"
echo '{' > "$T/junk.json";                  ck "unreadable json" 2 "cannot read" "$T/junk.json"
ck "missing file" 2 "cannot read" "$T/none.json"
[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
