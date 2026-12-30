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
# #4280: step 10 (role vps_claude_code) leaves a package, a repo file and
# an account; each needs an Uninstall box, <= 38 columns, behind a ci-skip
# line that names step 10. Names come from the role, not from this file.
R=${2:-$D/modules/vps-builder/roles/vps_claude_code}
user=$(sed -n 's/^vps_claude_user: *//p' "$R/defaults/main.yml")
repo=$(sed -n 's/^ *name: *\(claude-code\) *$/\1/p' "$R/tasks/main.yml" | head -1).repo
pkg=$(sed -n 's/^ *name: *\(claude-code\) *$/\1/p' "$R/tasks/main.yml" | head -1)
{ [ -n "$user" ] && [ -n "$pkg" ]; } || bad "cannot read names from $R"
# box = "ci-skip line, fence, command, fence" in the Uninstall section
boxes=$(awk '/^## Uninstall/{k=1;next} /^## /{k=0} k' "$Q" | awk '
  /^<!-- ci-skip:/{s=$0;next}
  /^```$/{ if(in_){in_=0; next} in_=1; next }
  in_{ print (s ~ /step 10/ ? "S10" : "ANY") "\t" $0; s="" }')
want() { # $1 = what, $2 = regex the box must match
  printf '%s\n' "$boxes" | grep -E "^S10	$2" >/dev/null || bad "no step 10 Uninstall box for $1"; }
want "package $pkg" "sudo dnf -y remove $pkg\$"
want "repo file $repo" ".*$repo"
want "linger of $user" "sudo loginctl disable-linger "
want "account $user" "sudo userdel -r "
want "guard for login $user" ".*U=$user.*id -un"
printf '%s\n' "$boxes" | grep '^S10' | cut -f2 | awk 'length>38{print "FAIL box over 38 columns: " $0; e=1} END{exit e}' || f=1
[ $f = 0 ] && echo "ok quickstart uninstall check names /usr/bin/claude and the step 10 parts"
exit $f
