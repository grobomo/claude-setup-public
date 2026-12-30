#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4215: quickstart step 10 hands the customer's Claude the pinned
# commit and the repo path: run the value boxes, the P box and the
# claude box in bash with a fake claude first on PATH that saves its
# arguments; the saved prompt must hold the full commit and the repo.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${1:-$D/wiki/howto/customer-quickstart.md}
f=0
bad() { echo "FAIL $1"; f=1; }
T=$(mktemp -d) && trap 'rm -rf "$T"' EXIT
s10=$(awk '/^### /{k=($0 ~ /^### Step 10:/);next} /^## /{k=0} k' "$Q")
blk=$(echo "$s10" | awk '/^```/{b=!b;next} b')
cl=$(echo "$blk" | grep -m1 '^claude ')
[ -n "$cl" ] || bad "no claude box in step 10"
{
  for v in A B V W P; do
    echo "$blk" | grep -m1 "^$v=" || bad "no $v= box in step 10"
  done
  echo "$cl"
} >"$T/run.sh"
mkdir "$T/bin"
printf '#!/bin/sh\nprintf "%%s\\n" "$@" >"%s/args"\n' "$T" >"$T/bin/claude"
chmod +x "$T/bin/claude"
PATH=$T/bin:$PATH bash "$T/run.sh" || bad "boxes did not run"
V=$(echo "$blk" | grep -m1 '^V=' | cut -d= -f2)
W=$(echo "$blk" | grep -m1 '^W=' | cut -d= -f2)
B=$(echo "$blk" | grep -m1 '^B=' | cut -d= -f2)
printf '%s' "$V$W" | grep -Eq '^[0-9a-f]{40}$' || bad "V+W is not a 40-char sha"
a=$(cat "$T/args" 2>/dev/null)
[ "$(wc -l <"$T/args")" = 1 ] || bad "claude got more than one argument"
case $a in *"~/set-up-new-vps.md"*) ;; *) bad "prompt lacks the guide path: $a" ;; esac
case $a in *"$V$W"*) ;; *) bad "prompt lacks the full commit: $a" ;; esac
case $a in *"$B"*) ;; *) bad "prompt lacks the repo path $B: $a" ;; esac
[ $f = 0 ] && echo "ok quickstart claude prompt holds the commit and the repo"
exit $f
