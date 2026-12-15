#!/bin/sh
# add-gsu-workers.sh (#603, part of #293 stage 2)
# Installed as /usr/local/sbin/claude-add-gsu-workers (root:root 0755),
# run as ONE step of the approval queue (wiki/queue/293.steps).
#
# Why a script: "claude-sudo-window install PLANUSER WORKER..." needs real
# account names. The queue's steps file lives in a public repo, so it
# cannot hold them. The names live in a root-owned file instead:
#   /etc/claude-gsu-workers.conf   (root:root, not writable by others)
#     PLANUSER=ACCOUNT      the manager's account (one line)
#     WORKER=ACCOUNT        one line per worker account
# The script takes NO arguments and reads nothing else from the caller:
# a caller cannot choose the accounts.
set -eu
NAME=claude-add-gsu-workers
CFG=/etc/claude-gsu-workers.conf
GSU=/usr/local/sbin/claude-sudo-window
GSUCONF=/etc/claude-sudo-window.conf

die() { echo "$NAME: $*" >&2; exit 1; }
[ $# -eq 0 ] || die "takes no arguments"
[ "$(id -u)" -eq 0 ] || die "must run as root"
[ -f "$CFG" ] || die "$CFG missing (create it, root-owned; see the sudo-window README)"
[ -x "$GSU" ] || die "$GSU missing: install gsu first"
[ -f "$GSUCONF" ] || die "$GSUCONF missing: gsu not installed"

# The config must be root's: owner uid 0, no group/other write.
OWN=$(stat -c '%u' "$CFG"); MODE=$(stat -c '%A' "$CFG")
[ "$OWN" = 0 ] || die "$CFG must be owned by root"
case $MODE in ?????-??-?) : ;; *) die "$CFG must not be group/other writable" ;; esac

NAMERE='[a-z_][a-z0-9_-]{0,31}'
okname() { printf '%s\n' "$1" | grep -qxE "$NAMERE"; }
PU=""; WORKERS=""
while IFS= read -r line || [ -n "$line" ]; do
  case $line in ''|'#'*) continue ;; esac
  key=${line%%=*}; val=${line#*=}
  okname "$val" || die "bad account name in $CFG"
  uid=$(id -u "$val" 2>/dev/null || echo 0)
  [ "$uid" != 0 ] || die "account '$val' missing or root"
  case $key in
    PLANUSER) [ -z "$PU" ] || die "PLANUSER twice"; PU=$val ;;
    WORKER) case " $WORKERS " in *" $val "*) die "worker '$val' twice" ;; esac
            WORKERS="$WORKERS $val" ;;
    *) die "unknown line in $CFG" ;;
  esac
done < "$CFG"
[ -n "$PU" ] || die "no PLANUSER in $CFG"
[ -n "$WORKERS" ] || die "no WORKER in $CFG"
for w in $WORKERS; do [ "$w" != "$PU" ] || die "PLANUSER is also a worker"; done

# gsu's install records SUDO_USER as the human account: keep the one
# already recorded (install only rewrites the conf, same human).
HUMAN=$(sed -n 's/^USER=//p' "$GSUCONF" | head -n 1)
okname "$HUMAN" || die "no valid USER= in $GSUCONF"

# shellcheck disable=SC2086
SUDO_USER=$HUMAN "$GSU" install "$PU" $WORKERS
echo "$NAME: ok, workers:$WORKERS"
