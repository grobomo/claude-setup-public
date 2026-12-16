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
#
# No config yet (the normal first run, so ONE gsu run does all of stage
# 2, no hand-made root file): the script derives the accounts from what
# root already trusts. PLANUSER = the PLANUSER= already in gsu's conf
# (stage 1). WORKERS = local accounts (uid >= 1000) whose name matches
# claude<digits>, minus PLANUSER and the human. Only root creates
# accounts, so a caller cannot add one. A config file, if present,
# overrides this (for other naming schemes).
set -eu
NAME=claude-add-gsu-workers
CFG=/etc/claude-gsu-workers.conf
GSU=/usr/local/sbin/claude-sudo-window
GSUCONF=/etc/claude-sudo-window.conf

die() { echo "$NAME: $*" >&2; exit 1; }
[ $# -eq 0 ] || die "takes no arguments"
[ "$(id -u)" -eq 0 ] || die "must run as root"
[ -x "$GSU" ] || die "$GSU missing: install gsu first"
[ -f "$GSUCONF" ] || die "$GSUCONF missing: gsu not installed"

NAMERE='[a-z_][a-z0-9_-]{0,31}'
okname() { printf '%s\n' "$1" | grep -qxE "$NAMERE"; }
# gsu's install records SUDO_USER as the human account: keep the one
# already recorded (install only rewrites the conf, same human).
HUMAN=$(sed -n 's/^USER=//p' "$GSUCONF" | head -n 1)
okname "$HUMAN" || die "no valid USER= in $GSUCONF"
PU=""; WORKERS=""
if [ ! -e "$CFG" ]; then
  # Derive (see the header). Fail closed on anything odd.
  PU=$(sed -n 's/^PLANUSER=//p' "$GSUCONF" | head -n 1)
  okname "$PU" || die "no config and no PLANUSER= in $GSUCONF to derive from"
  [ "$(id -u "$PU" 2>/dev/null || echo 0)" != 0 ] || die "PLANUSER '$PU' missing or root"
  for val in $(getent passwd | awk -F: '$3>=1000 && $1 ~ /^claude[0-9]+$/ {print $1}' | sort -u); do
    if [ "$val" = "$PU" ] || [ "$val" = "$HUMAN" ]; then continue; fi
    okname "$val" || continue
    WORKERS="$WORKERS $val"
  done
  [ -n "$WORKERS" ] || die "no config and no claude<N> worker accounts found"
  CFG=/dev/null
else
# The config must be root's: owner uid 0, no group/other write.
[ -f "$CFG" ] || die "$CFG is not a regular file"
OWN=$(stat -c '%u' "$CFG"); MODE=$(stat -c '%A' "$CFG")
[ "$OWN" = 0 ] || die "$CFG must be owned by root"
case $MODE in ?????-??-?) : ;; *) die "$CFG must not be group/other writable" ;; esac
fi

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
[ -n "$PU" ] || die "no PLANUSER"
[ -n "$WORKERS" ] || die "no WORKER"
for w in $WORKERS; do [ "$w" != "$PU" ] || die "PLANUSER is also a worker"; done

# shellcheck disable=SC2086
SUDO_USER=$HUMAN "$GSU" install "$PU" $WORKERS
echo "$NAME: ok, workers:$WORKERS"
