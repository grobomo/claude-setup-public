#!/bin/sh
# prune-sudo-io-logs.sh v1 (#754, step 6 of wiki/plans/disk-under-70.md,
# part of #719; decision 0080 narrows 0040)
# Root deletes sudo I/O session logs (sudoers log_output) older than
# N days, so /var/log/sudo-io stops growing without limit.
# Installed by the approval queue as a fixed root-owned script,
# /usr/local/sbin/claude-prune-sudo-io-logs (wiki/queue/754.steps).
#
#   claude-prune-sudo-io-logs run --days N [--dry-run]
#   claude-prune-sudo-io-logs install --days N   daily timer, then check
#   claude-prune-sudo-io-logs check      both cleanup timers scheduled
#   claude-prune-sudo-io-logs rollback   remove the timer (logs stay)
#
# How a session is found: every sudo I/O log dir holds a "timing"
# file, written for the whole session (man sudoers, "I/O LOG FILES").
# A session is old when its timing file was last written more than N
# days ago (find -mtime +N). This works for any iolog_file layout
# (default %{seq}: 00/00/01). Its dir is removed whole, then each
# parent that is now empty (rmdir only, up to the log dir).
# Safety:
#  - find -P never follows symlinks; rm -r removes a symlink itself,
#    never its target; -xdev and --one-file-system stay on one disk.
#  - the log dir itself must be a real dir, not a symlink.
#  - N must be 30..3650, so a typo cannot wipe recent audit data.
#  - the log dir comes from iolog_dir in /etc/sudoers{,.d}; default
#    /var/log/sudo-io. A value with % escapes or set twice is refused.
# --dry-run lists the dirs it would delete (first 50) and the total.
# A real (not dry) run that removed something writes one master-log line,
# maintenance.pruned level 1 (#2985, plan wiki/plans/master-log.md); a run
# that removed nothing writes none. Best effort: the writer's exit code and
# output are ignored. Writer: MASTER_LOG_CMD, else tools/master-log next to
# the repo copy; missing means no line.
# Test hooks, IGNORED when run as root: ROOT=DIR (all paths under
# DIR), SYSTEMCTL=CMD (fake).
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
fail() { echo "prune-sudo-io-logs: $*" >&2; exit 1; }
SC=systemctl
if [ "$(id -u)" = 0 ]; then R=""
else
  R=${ROOT:-}; SC=${SYSTEMCTL:-systemctl}
  [ -n "$R" ] || fail "run as root (from a gsu plan)"
fi
NAME=claude-prune-sudo-io-logs
BIN=/usr/local/sbin/$NAME
UNIT=$R/etc/systemd/system/$NAME
MARK='# managed by prune-sudo-io-logs.sh (#754)'
SHOW=50

CMD=${1:-}; [ $# -gt 0 ] && shift
DAYS=; DRY=0
while [ $# -gt 0 ]; do
  case $1 in
  --dry-run) DRY=1 ;;
  --days) [ $# -ge 2 ] || fail "--days needs a number"; DAYS=$2; shift ;;
  *) fail "unknown argument: $1" ;;
  esac
  shift
done
need_days() {
  case $DAYS in ''|*[!0-9]*) fail "--days N required (30..3650)" ;; esac
  if [ "$DAYS" -lt 30 ] || [ "$DAYS" -gt 3650 ]; then
    fail "--days $DAYS out of range (30..3650)"
  fi
}

# iolog_dir: the one value set in sudoers, else the default.
log_dir() {
  v=$(cat "$R/etc/sudoers" "$R"/etc/sudoers.d/* 2>/dev/null \
    | sed -n 's/^[[:space:]]*Defaults.*iolog_dir[[:space:]]*=[[:space:]]*"\{0,1\}\([^",[:space:]]*\).*/\1/p' \
    | sort -u)
  NL='
'
  case $v in
  '') echo /var/log/sudo-io ;;
  *"$NL"*|*%*) fail "iolog_dir is '$v' (escapes or set twice): prune it by hand" ;;
  /*) echo "$v" ;;
  *) fail "iolog_dir '$v' is not an absolute path" ;;
  esac
}

# put FILE: write stdin whole, atomically; refuse a symlink.
put() {
  [ ! -L "$1" ] || fail "$1 is a symlink"
  mkdir -p "$(dirname "$1")"
  t=$(mktemp "$1.XXXXXX")
  cat > "$t"; chmod 0644 "$t"; mv -f "$t" "$1"
}

# mlog LEVEL KIND SUBJECT MSG: one master-log line, never fails the run.
mlog() {
  w=${MASTER_LOG_CMD:-$(dirname "$0")/../../../tools/master-log}
  [ -x "$w" ] || return 0
  "$w" add maintenance "$2" "$1" "$3" "$4" </dev/null >/dev/null 2>&1 || true
}

prune() {
  D=$R$(log_dir)
  [ ! -L "$D" ] || fail "$D is a symlink"
  if [ ! -d "$D" ]; then echo "no sudo I/O logs ($D missing)"; return 0; fi
  L=$(mktemp); trap 'rm -f "$L"' EXIT
  # session dirs whose timing file is older than DAYS (not D itself)
  find -P "$D" -xdev -mindepth 2 -type f -name timing -mtime +"$DAYS" \
    -printf '%h\n' | sort -u > "$L"
  n=0; kb=0
  while IFS= read -r d; do
    if [ -L "$d" ] || [ ! -d "$d" ]; then continue; fi
    s=$(du -sk -- "$d" | cut -f1)
    n=$((n+1)); kb=$((kb+s))
    [ "$n" -le "$SHOW" ] && echo "${s}K ${d#"$R"}"
    [ "$DRY" = 1 ] && continue
    rm -rf --one-file-system -- "$d"
    p=$(dirname "$d")
    while [ "$p" != "$D" ] && rmdir -- "$p" 2>/dev/null; do
      p=$(dirname "$p")
    done
  done < "$L"
  [ "$n" -le "$SHOW" ] || echo "... and $((n-SHOW)) more"
  if [ "$DRY" = 1 ]; then w="would delete"; else w="deleted"; fi
  echo "$w $n session dirs older than $DAYS days, $((kb/1024))M"
  echo "now: $(du -sh -- "$D" | cut -f1) in ${D#"$R"}"
  if [ "$DRY" = 0 ] && [ "$n" -gt 0 ]; then
    mlog 1 maintenance.pruned sudo-io-logs "removed $n sudo I/O session dirs older than $DAYS days, $((kb/1024))M"
  fi
}

check() {
  ok=0
  for t in "$NAME.timer" systemd-tmpfiles-clean.timer; do
    s=$("$SC" is-active "$t" 2>&1 || true)
    echo "$t: $s"; [ "$s" = active ] || ok=1
  done
  [ $ok = 0 ] || fail "a cleanup timer is not active"
  echo "check ok: both cleanup timers active"
}

case $CMD in
run) need_days; prune ;;
install)
  need_days
  # the queue installs the script first (gsu-file); refuse otherwise
  [ -n "$R" ] || [ -x "$BIN" ] || fail "$BIN missing (gsu-file first)"
  # heredocs, not printf: the #225 lint wants Description= on
  # the line after the Unit header (repo convention)
  put "$UNIT.service" <<EOF
$MARK
[Unit]
Description=Delete sudo I/O logs older than the retention (#754)
[Service]
Type=oneshot
ExecStart=$BIN run --days $DAYS
Nice=10
IOSchedulingClass=idle
EOF
  put "$UNIT.timer" <<EOF
$MARK
[Unit]
Description=Daily sudo I/O log retention (#754)
[Timer]
OnCalendar=daily
RandomizedDelaySec=1h
Persistent=true
[Install]
WantedBy=timers.target
EOF
  "$SC" daemon-reload
  "$SC" enable --now "$NAME.timer"
  echo "installed: daily, keeps $DAYS days (undo: rollback)"
  check ;;
check) check ;;
rollback)
  "$SC" disable --now "$NAME.timer" || true
  for f in "$UNIT.service" "$UNIT.timer"; do
    if [ -f "$f" ] && grep -qx "$MARK" "$f"; then rm -f "$f"; fi
  done
  "$SC" daemon-reload
  echo "timer removed (logs already deleted stay deleted)" ;;
*) fail "usage: run --days N [--dry-run] | install --days N | check | rollback" ;;
esac
