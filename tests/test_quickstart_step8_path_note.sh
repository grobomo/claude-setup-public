#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #1199 (practice run, step 8 box 4): the installer ends with a "Setup notes"
# PATH warning and a command to run. Step 8 must say it is normal and not to
# type the command, or a customer edits a shell file the guide never mentions.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${1:-$D/wiki/howto/customer-quickstart.md}
f=0
bad() { echo "FAIL $1"; f=1; }
c=$(awk '/^### Step 8:/{k=1;next} /^### /{k=0} k && /^You should see:/' "$Q")
[ -n "$c" ] || bad "no You should see line in step 8"
case $c in *'Setup notes'*) ;; *) bad "step 8 does not name the Setup notes warning" ;; esac
case $c in *'not in your PATH'*) ;; *) bad "step 8 does not name the PATH warning" ;; esac
case $c in *'do not type'*) ;; *) bad "step 8 does not say to not type the shown command" ;; esac
[ $f = 0 ] && echo "ok quickstart step 8 explains the PATH warning"
exit $f
