#!/bin/bash
# Copy the console-runner lines of the received syslog off the log
# host, for the log check (#3709, part of #1199).
# Usage: fetch-received-log.sh TARGET REMOTE_FILE OUT
#   TARGET       ssh destination, e.g. USER@LOG-HOST (placeholder here)
#   REMOTE_FILE  a file under /var/log/remote/ on the log host
#   OUT          new local file (mode 0600); must not exist and must
#                not resolve inside the repo tree (symlinks followed)
# Prints one line: "fetched N console-runner lines". Then:
#   python3 -I modules/console-runner/log_sender.py check \
#       --local actions.jsonl --received OUT
# Only the console-runner lines are kept; other tags (other hosts'
# data) never reach OUT. A line is kept only when its syslog tag field
# (5th field "MMM DD HH:MM:SS HOST TAG", 3rd after an ISO timestamp) is
# console-runner: or console-runner[PID]: ; a message that merely
# contains "console-runner: " under another tag is dropped (#3921). Exit: 0 ok, 2 bad input (nothing run,
# nothing written; an OUT inside the repo tree is refused with
# "OUT is inside the repo tree", #3883), 1 ssh failed or no console-runner line (no OUT).
set -eu

die() { echo "fetch-received-log: $*" >&2; exit 2; }
[ $# -eq 3 ] || die "usage: TARGET REMOTE_FILE OUT"
target=$1 remote=$2 out=$3

printf '%s' "$target" | grep -Eqx '[A-Za-z0-9_][A-Za-z0-9_.@:-]*' ||
    die "TARGET must be a plain ssh destination"
case $remote in
/var/log/remote/*) ;;
*) die "REMOTE_FILE must be under /var/log/remote/" ;;
esac
case $remote in *..*) die "REMOTE_FILE must not hold '..'" ;; esac
printf '%s' "$remote" | grep -Eqx '/[A-Za-z0-9_./-]+' ||
    die "REMOTE_FILE has characters outside A-Za-z0-9_./-"
# Received syslog holds other hosts' data: never inside the repo tree,
# even through a symlinked directory (same rule as export_session.py).
repo=$(realpath -- "$(dirname -- "$0")/../..")
real=$(realpath -m -- "$out") || die "cannot resolve OUT"
case $real/ in
"$repo"/*) die "OUT is inside the repo tree: $out" ;;
esac
if [ -e "$out" ] || [ -L "$out" ]; then
    die "OUT exists (or is a symlink): $out"
fi

umask 077
tmp=$(mktemp "$out.XXXXXX") || die "cannot create a file next to OUT"
raw=$(mktemp "$out.raw.XXXXXX") || { rm -f "$tmp"; die "cannot create a file next to OUT"; }
trap 'rm -f "$tmp" "$raw"' EXIT

if ! ssh -o BatchMode=yes -- "$target" cat -- "$remote" > "$raw"; then
    echo "fetch-received-log: ssh failed" >&2
    exit 1
fi
awk '{ i = ($1 ~ /^[0-9][0-9][0-9][0-9]-/) ? 3 : 5 }
     $i == "console-runner:" || $i ~ /^console-runner\[[0-9]+\]:$/' "$raw" > "$tmp"
n=$(wc -l < "$tmp" | tr -d ' ')
if [ "$n" -eq 0 ]; then
    echo "fetch-received-log: no console-runner lines in $remote" >&2
    exit 1
fi
# ln fails if OUT appeared meanwhile: never overwrite.
ln "$tmp" "$out" 2>/dev/null || die "OUT appeared meanwhile: $out"
echo "fetched $n console-runner lines"
