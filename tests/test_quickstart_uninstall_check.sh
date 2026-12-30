#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #1199 (practice run STOP 17): after step 10 the claude_code role puts
# /usr/bin/claude on the VPS, so the Uninstall "Check" line must not say
# `command -v claude` prints nothing for everyone: it has to name
# /usr/bin/claude and the empty case (before step 10) and a home path.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${1:-$D/wiki/howto/customer-quickstart.md}
f=0
bad() { echo "FAIL $1"; f=1; }
c=$(awk '/^## Uninstall/{k=1;next} /^## /{k=0} k && /^Check:/' "$Q")
[ -n "$c" ] || bad "no Check line in Uninstall"
case $c in *'command -v claude'*) ;; *) bad "Check does not run command -v claude" ;; esac
case $c in *'/usr/bin/claude'*) ;; *) bad "Check does not name /usr/bin/claude (step 10 package)" ;; esac
case $c in *'/home/'*) ;; *) bad "Check does not name the home path as the bad result" ;; esac
case $c in *'prints nothing'*) ;; *) bad "Check lacks the empty case (no step 10)" ;; esac
[ $f = 0 ] && echo "ok quickstart uninstall check names /usr/bin/claude"
exit $f
