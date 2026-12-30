#!/bin/bash
# #4149: setup-disk-root-caps.sh as non-root in a fake root dir:
# journald drop-in (SystemMaxUse=300M), rotate then vacuum, journal
# check, rollback. S=path overrides (mutations).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$D/modules/system/maintenance/setup-disk-root-caps.sh}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf '#!/bin/sh\necho "$*" >> %s/calls\n' "$T" > "$T/sc"
# fake: after a vacuum to N MB, --disk-usage = N + active files (AC, default 80)
cat > "$T/jc" <<EOF
#!/bin/sh
echo "\$*" >> $T/calls
case "\$1" in
--vacuum-size=*) v=\${1#--vacuum-size=}; echo "\${v%M}" > $T/vac ;;
--disk-usage)
  if [ -n "\${JU:-}" ]; then u=\$JU
  elif [ -f $T/vac ]; then u=\$((\$(cat $T/vac) + \${AC:-80})).0M
  else u=120.0M; fi
  echo "Archived and active journals take up \$u in the file system." ;;
esac
exit 0
EOF
chmod +x "$T/sc" "$T/jc"
run() { ROOT=$T SYSTEMCTL=$T/sc JOURNALCTL=$T/jc sh "$S" "$@" 2>&1; }
fails=0
ck() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }
run apply >/dev/null; rc=$?
ck "apply rc 0" '[ $rc = 0 ]'
ck "drop-in has SystemMaxUse=300M" 'grep -qx SystemMaxUse=300M "$T/etc/systemd/journald.conf.d/50-size.conf"'
ck "restart, then rotate, then vacuum" '[ "$(grep -v "^--disk-usage" "$T/calls" | tr "
" "|")" = "restart systemd-journald|--rotate|--vacuum-size=200M|" ]'
out=$(JU=900.0M run check); rc=$?
rm -f "$T/calls"; AC=80 run apply >/dev/null; ck "apply ok with 80M active on top of the vacuum" '[ $? = 0 ]'
rm -f "$T/calls"; AC=150 run apply >/dev/null; ck "apply fails when active files push it to the cap" '[ $? != 0 ]'
ck "check fails at 900M journal" '[ $rc != 0 ] && echo "$out" | grep -q "under 300"'
run check >/dev/null; ck "check ok at 120M" '[ $? = 0 ]'
run rollback >/dev/null; rc=$?
ck "rollback removes the drop-in" '[ $rc = 0 ] && [ ! -e "$T/etc/systemd/journald.conf.d/50-size.conf" ]'
sh "$S" check >/dev/null 2>&1; ck "non-root without ROOT refused" '[ $? != 0 ]'
[ $fails = 0 ] && { echo "PASS all"; exit 0; }
echo "FAIL: $fails"; exit 1
