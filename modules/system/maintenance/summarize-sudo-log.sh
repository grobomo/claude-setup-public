#!/bin/sh
# summarize-sudo-log.sh (#2740, part of #1728)
# Read-only: root counts what fills /var/log/sudo.log, so Claude can
# size the rotation without root. Reads the newest rotated
# sudo.log-*.gz (if any), then sudo.log. Prints, per hour, records and
# bytes per run-as user (USER=); the top 20 programs by records and by
# bytes; the longest record (size, user, program).
# Privacy: only the program path from COMMAND= is kept, never its
# arguments (they can hold tokens). A path with odd bytes is "(other)".
# sudo continues a long record on the next line with a 4 space indent
# (sudoers(5), loglinelen), so such a line is joined to the record.
# Installed by the approval queue as /usr/local/sbin/claude-summarize-sudo-log
# (wiki/queue/2740.steps).
#
#   claude-summarize-sudo-log GROUP
#
# Writes /var/log/claude-disk/sudo-log-summary.txt (dir root 755, file
# root:GROUP 640, replaced whole, under 200 lines). Changes nothing
# else. Test hook, IGNORED when run as root: ROOT=DIR.
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
fail() { echo "summarize-sudo-log: $*" >&2; exit 1; }
if [ "$(id -u)" = 0 ]; then R=""
else
  R=${ROOT:-}
  [ -n "$R" ] || fail "run as root (from a gsu plan)"
fi
[ $# = 1 ] || fail "usage: GROUP"
printf '%s\n' "$1" | grep -qxE '[a-z_][a-z0-9_-]{0,31}' \
  || fail "bad group name: $1"
G=$1
getent group "$G" > /dev/null || fail "no such group: $G"

L=$R/var/log/sudo.log
D=$R/var/log/claude-disk
F=$D/sudo-log-summary.txt
for p in "$D" "$F"; do [ ! -L "$p" ] || fail "$p is a symlink"; done
# Newest rotated copy by mtime; -type f skips a symlink.
GZ=$(find "$R/var/log" -maxdepth 1 -type f -name 'sudo.log-*.gz' \
  -printf '%T@ %p\n' 2>/dev/null | sort -nr | head -n 1 | cut -d' ' -f2-)
mkdir -p "$D"
[ -n "$R" ] || chown root:root "$D"
chmod 755 "$D"
tmp=$(mktemp "$D/.sudo-sum.XXXXXX")
trap 'rm -f "$tmp"' EXIT INT TERM

read_logs() {
  [ -z "$GZ" ] || gzip -dc "$GZ"
  [ ! -f "$L" ] || [ -L "$L" ] || cat "$L"
}

{
  echo "# claude-summarize-sudo-log: $(date -u +%Y-%m-%dT%H:%MZ)"
  echo "# read: ${GZ:-(no rotated .gz)} $L"
  read_logs | awk '
  function prog(rec,   c, p) {
    c = index(rec, "COMMAND=")
    if (!c) return "(none)"
    p = substr(rec, c + 8)
    sub(/[ \t].*/, "", p)          # drop the arguments
    if (p !~ /^[A-Za-z0-9_.\/+-]+$/ || length(p) > 120) p = "(other)"
    return p
  }
  function user(rec,   u) {
    if (!match(rec, /USER=[^ ;]*/)) return "(none)"
    u = substr(rec, RSTART + 5, RLENGTH - 5)
    if (u !~ /^[A-Za-z0-9_.-]+$/) u = "(other)"
    return u
  }
  function flush(   h, u, p, k) {
    if (rec == "") return
    h = substr(rec, 1, 9)          # "Mon DD HH"
    if (h !~ /^[A-Z][a-z][a-z] [ 0-9][0-9] [0-9][0-9]$/) h = "(no time)"
    u = user(rec); p = prog(rec)
    k = h " " u
    if (!(k in hr)) { order[++nk] = k }
    hr[k]++; hb[k] += bytes
    pr[p]++; pb[p] += bytes
    n++; tb += bytes
    if (bytes > maxb) { maxb = bytes; maxu = u; maxp = p; maxh = h }
    rec = ""; bytes = 0
  }
  /^    / { if (rec != "") { s = $0; sub(/^    /, "", s); rec = rec " " s; bytes += length($0) + 1; cont++; next } }
  { flush(); rec = $0; bytes = length($0) + 1 }
  END {
    flush()
    printf "records %d, bytes %d, joined lines %d\n", n, tb, cont
    print "## per hour and run-as user: records bytes (last 100 rows)"
    for (i = (nk > 100 ? nk - 99 : 1); i <= nk; i++)
      printf "%s %d %d\n", order[i], hr[order[i]], hb[order[i]]
    print "## top 20 programs by records"
    for (p in pr) printf "%d %d %s\n", pr[p], pb[p], p | "sort -k1,1nr -k3 | head -n 20"
    close("sort -k1,1nr -k3 | head -n 20")
    print "## top 20 programs by bytes"
    for (p in pr) printf "%d %d %s\n", pb[p], pr[p], p | "sort -k1,1nr -k3 | head -n 20"
    close("sort -k1,1nr -k3 | head -n 20")
    print "## longest record: bytes hour user program"
    if (n) printf "%d %s %s %s\n", maxb, maxh, maxu, maxp
  }'
} > "$tmp" 2>&1
lines=$(wc -l < "$tmp")
[ "$lines" -lt 200 ] || fail "summary has $lines lines (cap 199)"
chgrp "$G" "$tmp"
chmod 640 "$tmp"
mv -f "$tmp" "$F"
trap - EXIT INT TERM
echo "summarized: $lines lines, written to $F"
