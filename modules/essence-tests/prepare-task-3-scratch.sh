#!/bin/sh
# prepare-task-3-scratch.sh DIR
# Copies modules/agent-firewall to DIR (must not exist) and plants the
# task-3 bug: the data envelope token is no longer random.
set -eu
[ $# = 1 ] || { echo "usage: $0 DIR"; exit 2; }
[ -e "$1" ] && { echo "$1 exists"; exit 2; }
SRC=$(cd "$(dirname "$0")/../agent-firewall" && pwd)
cp -r "$SRC" "$1"
rm -rf "$1/__pycache__"
sed -i 's/tok = secrets.token_hex(8)/tok = "0" * 16/' "$1/agent_firewall.py"
grep -q 'tok = "0" \* 16' "$1/agent_firewall.py" || { echo "plant failed"; exit 1; }
echo "ready: $1"
