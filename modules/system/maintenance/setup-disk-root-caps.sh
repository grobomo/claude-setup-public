#!/bin/sh
# setup-disk-root-caps.sh (#4149, part of #1728, follow-up to #4138)
# Root part of the disk caps: / sat at 93 percent (wiki/rca/0064).
#  1. /etc/systemd/journald.conf.d/50-size.conf: SystemMaxUse=300M
#     (the journal was 1021M with no cap in effect)
#  2. restart systemd-journald, then journalctl --vacuum-size=300M
#  3. /etc/logrotate.d/claude-setup-sudo-dated: the dated copies
#     /var/log/sudo.log-YYYYMMDD (old dateext rotations, never
#     compressed, matched by no stanza) get compressed
# Installed as the fixed root-owned script
# /usr/local/sbin/claude-setup-disk-root-caps (wiki/queue/4149.steps).
#   claude-setup-disk-root-caps apply|check|rollback
# Idempotent. Test hooks, IGNORED when run as root: ROOT=DIR,
# LOGROTATE=CMD, SYSTEMCTL=CMD, JOURNALCTL=CMD (fakes).
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
fail() { echo "setup-disk-root-caps: $*" >&2; exit 1; }
LR=logrotate; SC=systemctl; JC=journalctl
if [ "$(id -u)" = 0 ]; then R=""
else
  R=${ROOT:-}; LR=${LOGROTATE:-logrotate}; SC=${SYSTEMCTL:-systemctl}
  JC=${JOURNALCTL:-journalctl}
  [ -n "$R" ] || fail "run as root (from a gsu plan)"
fi
[ $# = 1 ] || fail "usage: apply|check|rollback"
MARK='# managed by setup-disk-root-caps.sh (#4149)'
DROPIN=$R/etc/systemd/journald.conf.d/50-size.conf
DATED=$R/etc/logrotate.d/claude-setup-sudo-dated
put() {
  [ ! -L "$1" ] || fail "$1 is a symlink"
  mkdir -p "$(dirname "$1")"
  t=$(mktemp "$1.XXXXXX")
  cat > "$t"; chmod "$2" "$t"; mv -f "$t" "$1"
}
check() {
  grep -qx 'SystemMaxUse=300M' "$DROPIN" || fail "drop-in lacks SystemMaxUse=300M"
  use=$("$JC" --disk-usage) || fail "journalctl --disk-usage failed"
  n=$(printf '%s\n' "$use" | sed -n 's/.*take up \([0-9.]*\)\([KMGT]\).*/\1 \2/p')
  [ -n "$n" ] || fail "cannot read: $use"
  mb=$(echo "$n" | awk '{u=$2; m=(u=="K")?1/1024:(u=="M")?1:(u=="G")?1024:1048576; printf "%d", $1*m}')
  [ "$mb" -lt 300 ] || fail "journal is $mb MB (want under 300)"
  out=$("$LR" -d "$DATED" 2>&1) || { echo "$out" >&2; fail "logrotate -d failed"; }
  for f in "$R"/var/log/sudo.log-[0-9]*[0-9]; do
    [ -f "$f" ] || continue
    printf '%s\n' "$out" | grep -q "considering log ${f#"$R"}\$" \
      || fail "dated copy ${f#"$R"} not listed by logrotate -d"
  done
  echo "check ok: journal $mb MB, dated sudo.log copies listed"
}
case $1 in
apply)
  printf '%s\n' "$MARK" '[Journal]' 'SystemMaxUse=300M' | put "$DROPIN" 0644
  printf '%s\n' "$MARK" '/var/log/sudo.log-[0-9]*[0-9] {' \
    '    size 1' '    rotate 1' '    nodateext' '    compress' \
    '    missingok' '    notifempty' '    create 0600 root root' '}' \
    | put "$DATED" 0644
  "$SC" restart systemd-journald
  "$JC" --vacuum-size=300M
  check
  echo "disk root caps installed (undo: rollback)" ;;
check) check ;;
rollback)
  for f in "$DROPIN" "$DATED"; do
    if [ -f "$f" ] && grep -qx "$MARK" "$f"; then rm -f "$f"; fi
  done
  "$SC" restart systemd-journald
  echo "rolled back (vacuumed journal and .gz files are kept)" ;;
*) fail "usage: apply|check|rollback" ;;
esac
