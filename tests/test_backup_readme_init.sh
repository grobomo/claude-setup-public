#!/bin/bash
# #2441: step 3 of modules/backup/README.md makes the repo with --repo and
# --password-file (the backup script reads both from its config), in a
# fenced block at most 38 columns wide. README_FILE overrides the file.
D=$(cd "$(dirname "$0")/.." && pwd)
rd=${README_FILE:-$D/modules/backup/README.md}
step=$(awk '/^3\. /{f=1;next} /^4\. /{f=0} f' "$rd")
fail=0
echo "$step" | grep -q 'restic init' || { echo "FAIL: step 3 has no restic init"; fail=1; }
for o in --repo --password-file; do
  echo "$step" | grep -qe "$o " || { echo "FAIL: step 3 lacks $o"; fail=1; }
done
w=$(echo "$step" | awk '/^ *```/{b=!b;next} b{ if(length($0)>m)m=length($0)} END{print m+0}')
[ "$w" -le 38 ] || { echo "FAIL: block is $w columns, max 38"; fail=1; }
[ $fail = 0 ] && echo "ok: backup README init step has --repo and --password-file"
exit $fail
