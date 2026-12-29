#!/bin/sh
# summarize-sudo-log.sh (#2740, part of #1728)
# Read-only: root counts what fills /var/log/sudo.log, so Claude can
# size the rotation without root. Reads the newest rotated
# sudo.log-*.gz (if any), then sudo.log. Prints, per hour, records and
# bytes per run-as user (USER=); the top 20 programs by records and by
# bytes; the longest record (size, user, program). For the top 3
# programs by bytes (#2878): the top 10 PWD= values by bytes, and
# the top 10 parent program x argv-length pairs by bytes (parent =
# last record with another program, approximate), and
# records/bytes per argument-count band and per longest-argument band
# (words split on spaces, so approximate). Only sizes, never values.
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
  function pwd(rec,   c, d) {
    c = index(rec, "PWD=")
    if (!c) return "(none)"
    d = substr(rec, c + 4)
    sub(/ ;.*/, "", d)
    if (d !~ /^[A-Za-z0-9_.\/+-]+$/ || length(d) > 120) d = "(other)"
    return d
  }
  # Sets nband (word count) and lband (longest word): sizes only.
  function args(rec,   c, n, i, w, m) {
    c = index(rec, "COMMAND=")
    n = c ? split(substr(rec, c + 8), w, " ") : 0
    m = 0
    for (i = 1; i <= n; i++) if (length(w[i]) > m) m = length(w[i])
    nband = n < 10 ? 1 : n < 100 ? 2 : n < 1000 ? 3 : 4
    lband = m < 100 ? 1 : m < 1000 ? 2 : m < 10000 ? 3 : 4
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
    d = pwd(rec)
    k = p SUBSEP d; if (!(k in dr)) npwd[p]++; dr[k]++; db[k] += bytes
    args(rec)
    # parent (approx): the last record with another program before this
    # one; the log has no parent field. Argv length = chars after the
    # program path, banded. Only sizes and program paths (#4069).
    if (p != prevp) { diffp = prevp; prevp = p }
    c = index(rec, "COMMAND="); al = c ? length(rec) - c - 7 - length(substr(rec, c + 8, index(substr(rec, c + 8) " ", " ") - 1)) : 0
    ab = al < 100 ? 1 : al < 1000 ? 2 : al < 10000 ? 3 : 4
    k = p SUBSEP diffp SUBSEP ab; gr[k]++; gb[k] += bytes
    k = p SUBSEP "n" nband; nr[k]++; nb[k] += bytes
    k = p SUBSEP "l" lband; nr[k]++; nb[k] += bytes
    rec = ""; bytes = 0
  }
  /^    / { if (rec != "") { s = $0; sub(/^    /, "", s); rec = rec " " s; bytes += length($0) + 1; cont++; next } }
  { flush(); rec = $0; bytes = length($0) + 1 }
  END {
    flush()
    printf "records %d, bytes %d, joined lines %d\n", n, tb, cont
    print "## per hour and run-as user: records bytes (last 40 rows)"
    for (i = (nk > 40 ? nk - 39 : 1); i <= nk; i++)
      printf "%s %d %d\n", order[i], hr[order[i]], hb[order[i]]
    print "## top 20 programs by records"
    for (p in pr) printf "%d %d %s\n", pr[p], pb[p], p | "sort -k1,1nr -k3 | head -n 20"
    close("sort -k1,1nr -k3 | head -n 20")
    print "## top 20 programs by bytes"
    for (p in pr) printf "%d %d %s\n", pb[p], pr[p], p | "sort -k1,1nr -k3 | head -n 20"
    close("sort -k1,1nr -k3 | head -n 20")
    print "## longest record: bytes hour user program"
    if (n) printf "%d %s %s %s\n", maxb, maxh, maxu, maxp
    split("1-9 10-99 100-999 1000+", NL, " ")
    split("<100 100-999 1000-9999 10000+", AL, " ")
    split("<100 100-999 1000-9999 10000+", LL, " ")
    print "## top 3 programs by bytes: breakdown (#2878)"
    for (t = 1; t <= 3; t++) {
      best = ""; bb = -1
      for (p in pb) if (!(p in done) && (pb[p] > bb || (pb[p] == bb && p < best))) { best = p; bb = pb[p] }
      if (best == "") break
      done[best] = 1; p = best
      printf "### %s: records %d, bytes %d, PWD values %d\n", p, pr[p], pb[p], npwd[p]
      print "PWD top 10 by bytes: bytes records pwd"
      cmd = "sort -k1,1nr -k3 | head -n 10"
      for (k in db) { split(k, kk, SUBSEP); if (kk[1] == p) printf "%d %d %s\n", db[k], dr[k], kk[2] | cmd }
      close(cmd)
      print "parent program x argv chars band (approx): bytes records parent band"
      cmd = "sort -k1,1nr -k3 -k4 | head -n 10"
      for (k in gb) { split(k, kk, SUBSEP); if (kk[1] == p) printf "%d %d %s %s\n", gb[k], gr[k], (kk[2] == "" ? "(first)" : kk[2]), AL[kk[3]] | cmd }
      close(cmd)
      print "argument count (approx, by spaces): band records bytes"
      for (i = 1; i <= 4; i++) printf "args %s %d %d\n", NL[i], nr[p SUBSEP "n" i], nb[p SUBSEP "n" i]
      print "longest argument (chars): band records bytes"
      for (i = 1; i <= 4; i++) printf "maxarg %s %d %d\n", LL[i], nr[p SUBSEP "l" i], nb[p SUBSEP "l" i]
    }
  }'
} > "$tmp" 2>&1
lines=$(wc -l < "$tmp")
[ "$lines" -lt 200 ] || fail "summary has $lines lines (cap 199)"
chgrp "$G" "$tmp"
chmod 640 "$tmp"
mv -f "$tmp" "$F"
trap - EXIT INT TERM
echo "summarized: $lines lines, written to $F"
