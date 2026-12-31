#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4457: run each [customer box] of part 5 of the set-up guide alone,
# in an empty shell (env -i, bash -u, stub root commands), so a box
# that leans on a variable from an earlier box fails here, not at the
# customer's prompt after a reboot. Boxes are picked by the marker
# rule of test_set_up_new_vps_doc.sh (marker in one of the two
# paragraphs before the box). Usage: bash tests/test_set_up_new_vps_box_env.sh [GUIDE]
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
G=${1:-$D/wiki/howto/set-up-new-vps.md}
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/stub" "$T/boxes" "$T/home/vb/x/modules"
cp -r "$D/modules/vps-builder" "$T/home/vb/x/modules/vps-builder"
for c in sudo dnf ansible-playbook systemctl; do
  printf '#!/bin/sh\necho "%s $*" >> "$HOME/stub.log"\nexit 0\n' "$c" > "$T/stub/$c"
  chmod +x "$T/stub/$c"
done
# cut part 5; write each customer box to boxes/NN (4-space indent removed)
awk -v out="$T/boxes" '
  /^## 5\./{p=1;next} /^## /{p=0}
  !p{next}
  /^    /{ if(!inb){inb=1; n++; mark=(prev ~ /\[customer box\]/ || pp ~ /\[customer box\]/)}
    if(mark){ f=sprintf("%s/%02d",out,n); sub(/^    /,""); print > f }
    next }
  /^$/{inb=0; next}
  {inb=0; pp=prev; prev=$0}' "$G"
f=0
cnt=0
for b in "$T"/boxes/*; do
  [ -f "$b" ] || continue
  cnt=$((cnt+1))
  first=$(head -n1 "$b")
  echo "box: $first"
  rm -rf "$T/home/.config" "$T/home/vb/dry-run.log" "$T/home/vb/real-run.log"
  err=$(env -i HOME="$T/home" PATH="$T/stub:/usr/bin:/bin" \
    bash -u -c "$(cat "$b")" 2>&1 >/dev/null </dev/null)
  rc=$?
  if [ $rc != 0 ]; then
    echo "FAIL box '$first': $(echo "$err" | tail -n1)"
    f=1
  fi
done
[ "$cnt" -gt 0 ] || { echo "FAIL part 5 has no customer box"; f=1; }
[ $f = 0 ] && echo "ok $cnt customer boxes"
exit $f
