#!/usr/bin/env bash
# Tests for sysusers_explains in claude-sudo-window.sh (#2603):
# a planned systemd-sysusers group add is explained; anything else
# still alerts. Temp dirs only; refuses to run as root.
set -u
[ "$(id -u)" -ne 0 ] || { echo "refusing to run as root"; exit 1; }
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=$HERE/modules/claude/gsu-run/claude-sudo-window.sh
[ ! -L "$S" ] || { echo "refusing symlink"; exit 1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sed -n '/^sysusers_explains() {/,/^}/p' "$S" > "$T/f.sh"
export SYSUSERS_D=$T/sysusers.d
# shellcheck disable=SC1091
. "$T/f.sh"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
mkdir "$SYSUSERS_D"; printf 'g pain-inputs - -\nu x - "x"\n' > "$SYSUSERS_D/p.conf"
mkdir -p "$T/d/before" "$T/etc"; G=$T/etc/group
printf 'root:x:0:\nwheel:x:10:\n' > "$T/d/before/group"
printf 'root:x:0:\nwheel:x:10:\npain-inputs:x:990:\n' > "$T/G"
cp "$T/G" "$G"
printf '== step 1 (gsu-run): systemd-sysusers\n' > "$T/d/run.log"
echo systemd-sysusers > "$T/d/cmdwords.txt"
check "1 planned group add: no alert" 'sysusers_explains "$G" "$T/d"'
printf 'evil:x:991:\n' >> "$G"
check "2 extra group line: alert" '! sysusers_explains "$G" "$T/d"'
printf 'root:x:0:\nwheel:x:10:bob\npain-inputs:x:990:\n' > "$G"
check "3 member added to existing group: alert" '! sysusers_explains "$G" "$T/d"'
cp "$T/G" "$G"; echo > "$T/d/cmdwords.txt"
check "4 no sysusers step: alert" '! sysusers_explains "$G" "$T/d"'
printf 'root:x:0:\n' > "$G"
echo systemd-sysusers > "$T/d/cmdwords.txt"
check "5 line removed: alert" '! sysusers_explains "$G" "$T/d"'
cp "$T/d/before/group" "$G"
check "6 nothing added: alert" '! sysusers_explains "$G" "$T/d"'
printf 'root:x:0:\nwheel:x:10:\npain-inputs:x:990:\n' > "$G"
rm "$SYSUSERS_D/p.conf"
check "7 no g line in sysusers.d: alert" '! sysusers_explains "$G" "$T/d"'
printf 'g pain-inputs - -\n' > "$T/real.conf"; ln -s "$T/real.conf" "$SYSUSERS_D/p.conf"
check "8 symlinked sysusers.d file ignored: alert" '! sysusers_explains "$G" "$T/d"'
rm "$SYSUSERS_D/p.conf"; printf 'g pain-inputs - -\n' > "$SYSUSERS_D/p.conf"
mv "$T/d/before/group" "$T/b"; ln -s "$T/b" "$T/d/before/group"
check "9 symlinked before copy: alert" '! sysusers_explains "$G" "$T/d"'
rm "$T/d/before/group"; cp "$T/b" "$T/d/before/group"
check "10 restored: explained again" 'sysusers_explains "$G" "$T/d"'
printf 'root:x:0:\npain-inputs:x:990:\n' > "$G"
check "14 listed group added but another removed: alert" '! sysusers_explains "$G" "$T/d"'
printf 'root:x:0:\nwheel:x:10:\npain-inputs:x:990:claude\n' > "$G"
check "15 added group with member: alert" '! sysusers_explains "$G" "$T/d"'
cp "$T/G" "$G"
# script that calls sysusers
printf '#!/bin/sh\nsystemd-sysusers\n' > "$T/inst.sh"; : > "$T/d/cmdwords.txt"
printf '== step 1 (gsu-run): %s/inst.sh\n' "$T" > "$T/d/run.log"
check "11 script that calls it explains" 'sysusers_explains "$G" "$T/d"'
printf '#!/bin/sh\ntrue\n' > "$T/inst.sh"
check "12 script that does not: alert" '! sysusers_explains "$G" "$T/d"'
check "16 script has no SYSUSERS_D env override" '! grep -q "SYSUSERS_D=\${" "$S"'
cp "$T/G" "$G"
cp "$T/G" "$G"
echo systemd-sysusers > "$T/d/cmdwords.txt"
printf 'root:x:0:\nwheel:x:10:\npain-inputs:x:0:\n' > "$G"
check "17 added group with GID 0: alert" '! sysusers_explains "$G" "$T/d"'
printf 'root:x:0:\nwheel:x:10:\npain-inputs:x:10:\n' > "$G"
check "18 added group reusing a GID: alert" '! sysusers_explains "$G" "$T/d"'
printf 'root:x:0:\nwheel:x:10:\npain-inputs:x:991:\n' > "$G"
check "24 fresh GID with sysusers step: explained" 'sysusers_explains "$G" "$T/d"'
mkdir -p "$T/g/before"; echo systemd-sysusers > "$T/g/cmdwords.txt"
printf 'root:::\nwheel:::\n' > "$T/g/before/gshadow"
printf 'root:::\nwheel:::\npain-inputs:!::\n' > "$T/gshadow"
mkdir -p "$T/z/before"; cp "$T/g/cmdwords.txt" "$T/z/"
printf 'wheel:x:10:\n' > "$T/z/before/group"
printf 'wheel:x:10:\npain-inputs:x:0:\n' > "$T/z/group"
check "23 GID 0 not in before copy: alert" '! sysusers_explains "$T/z/group" "$T/z"'
check "19 clean gshadow add: explained" 'sysusers_explains "$T/gshadow" "$T/g"'
printf 'root:::\nwheel:::\npain-inputs:!:claude:\n' > "$T/gshadow"
check "20 gshadow admins added: alert" '! sysusers_explains "$T/gshadow" "$T/g"'
printf 'root:::\nwheel:::\npain-inputs:!::claude\n' > "$T/gshadow"
check "21 gshadow member added: alert" '! sysusers_explains "$T/gshadow" "$T/g"'
printf 'root:::\nwheel:::\npain-inputs:$6$x::\n' > "$T/gshadow"
check "22 gshadow with password hash: alert" '! sysusers_explains "$T/gshadow" "$T/g"'
cp "$T/G" "$G"
printf 'g aa - -\ng bb - -\n' > "$SYSUSERS_D/p.conf"
cp "$T/d/before/group" "$G"; printf 'aa:x:5001:\nbb:x:5002:\n' >> "$G"
check "25 conf with two g lines explains both adds" 'sysusers_explains "$G" "$T/d"'
cp "$T/d/before/group" "$G"; printf 'aa:x:5001:\n:x:5003:\n' >> "$G"
check "26 added :x:N: line with empty name: alert" '! sysusers_explains "$G" "$T/d"'
printf 'g pain-inputs - -\n' > "$SYSUSERS_D/p.conf"; cp "$T/G" "$G"
check "13 other file never explained" '! sysusers_explains /etc/passwd "$T/d"'
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
