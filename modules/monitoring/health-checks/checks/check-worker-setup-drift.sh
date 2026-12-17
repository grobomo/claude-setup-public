#!/bin/bash
# check-worker-setup-drift.sh (#758, part of #224): alert only, never
# fixes. Runs `tools/setup-worker-account --check USER` for every
# worker (local claudeN accounts plus the roster, lines "HOST USER
# MAXCONC") and prints one line per problem: "claude5@vps2: FAIL
# board repo". A remote host that does not answer gives one line,
# "claude5@vps2: unreachable", not a FAIL list. All OK: prints
# nothing, exit 0. A problem: exit 1. Fix by hand: re-run
# setup-worker-account (wiki/howto/login-remote-worker.md).
# Test hooks: WORKER_LIST (file of lines "HOST USER", HOST "local"
# for a local account; replaces the real list), CHECK_CMD (run as
# CHECK_CMD HOST USER; prints setup-worker-account --check lines),
# PROBE_CMD (run as PROBE_CMD HOST USER; non-zero = unreachable),
# ROUTE_ROSTER (roster file), LOCAL_WORKERS_CMD (prints "local USER"
# lines for the local accounts; default: the getent passwd claude2-9
# lines; only used with no WORKER_LIST, #899).
# --list: print "HOST USER LOGIN" for every worker and exit (the one
# worker list; tools/deploy-main re-syncs workers from it, #888).
# Login alias: the roster HOST is often the worker-ctl alias "HOST-ctl"
# (ssh key with forced command worker-ctl); login-remote-worker --run
# needs the login alias "HOST". So the probe and the check use HOST
# with a trailing "-ctl" stripped. Override: a roster comment
# "# login=ALIAS" on the line (or a 3rd field in WORKER_LIST).
set -u
here=$(cd "$(dirname "$0")" && pwd)
R=$(cd "$here/../../../.." && pwd)
ROSTER=${ROUTE_ROSTER:-$HOME/.config/claude-setup/workers}

local_workers() {
  getent passwd 2>/dev/null | sed -n 's/^\(claude[2-9]\):.*/local \1/p'
}

list() {
  if [ -n "${WORKER_LIST:-}" ]; then cat "$WORKER_LIST" 2>/dev/null; return 0; fi
  ${LOCAL_WORKERS_CMD:-local_workers}
  [ -r "$ROSTER" ] && awk '{l=""; if (match($0,/#[ \t]*login=[^ \t]+/)) {l=substr($0,RSTART,RLENGTH); sub(/.*login=/,"",l)}
      sub(/#.*/,"")} NF==3 && $1!="local" {print $1, $2, l}' "$ROSTER"
  return 0
}

default_probe() { "$R/tools/login-remote-worker" --run "$1" "$2" true; }
default_check() {
  if [ "$1" = local ]; then "$R/tools/setup-worker-account" --check "$2"
  else RUN="$R/tools/login-remote-worker --run $1 $2" SKIP_RULES=1 \
    "$R/tools/setup-worker-account" --check "$2"; fi
}

bad=0
if [ "${1:-}" = --list ]; then
  while read -r host user login; do
    [ -n "${host:-}" ] && [ -n "${user:-}" ] || continue
    echo "$host $user ${login:-${host%-ctl}}"
  done < <(list | sort -u)
  exit 0
fi
while read -r host user login; do
  [ -n "${host:-}" ] && [ -n "${user:-}" ] || continue
  id="$user@$host"
  [ -n "${login:-}" ] || login=${host%-ctl}
  if [ "$host" != local ]; then
    if ! ${PROBE_CMD:-default_probe} "$login" "$user" </dev/null >/dev/null 2>&1; then
      echo "$id: unreachable"; bad=1; continue
    fi
  fi
  out=$(${CHECK_CMD:-default_check} "$login" "$user" </dev/null 2>&1); rc=$?
  fails=$(printf '%s\n' "$out" | sed -n 's/^FAIL  *//p')
  if [ -n "$fails" ]; then
    printf '%s\n' "$fails" | sed "s|^|$id: FAIL |"; bad=1
  elif [ $rc != 0 ]; then
    echo "$id: check failed (exit $rc)"; bad=1
  fi
done < <(list | sort -u)
exit $bad
