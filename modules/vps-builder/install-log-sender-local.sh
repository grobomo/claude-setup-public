#!/bin/sh
# Install log forwarding on THIS host with a pre-signed cert (#68).
# Usage: install-log-sender-local.sh [--check] NAME KEY_FILE CERT_FILE \
#            LOG_SERVER LOG_SERVER_NAME
#   NAME             host name in the cert (as given to make-log-request.sh)
#   KEY_FILE         the key make-log-request.sh made
#   CERT_FILE        the cert from the sign-log-cert run
#   LOG_SERVER       address of the log host
#   LOG_SERVER_NAME  name in the log host's cert
#   --check          dry run, changes nothing
# Run as root (a gsu run). Needs ansible-core + rhel-system-roles.
# Exit: 0 ok, 2 bad input, else ansible's code.
set -eu
die() { echo "install-log-sender-local: $*" >&2; exit 2; }
CHECK=
if [ "${1:-}" = "--check" ]; then CHECK=--check; shift; fi
[ $# -eq 5 ] || die "usage: install-log-sender-local.sh [--check] NAME KEY_FILE CERT_FILE LOG_SERVER LOG_SERVER_NAME"
NAME=$1; KEY=$2; CERT=$3; SRV=$4; SRVNAME=$5
HOSTRE='[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?'
for v in "$NAME" "$SRVNAME"; do
    printf '%s' "$v" | grep -Eqx "$HOSTRE" || die "bad host name: $v"
done
printf '%s' "$SRV" | grep -Eqx "$HOSTRE|[0-9A-Fa-f:]+" || die "bad log server address: $SRV"
for f in "$KEY" "$CERT"; do
    case $f in /*) ;; *) die "use an absolute path: $f" ;; esac
    printf '%s' "$f" | grep -Eqx '[A-Za-z0-9_./-]+' || die "plain path characters only: $f"
    # Root copies these files (cert as 0644): a symlink to a root-only file would leak it.
    [ ! -L "$f" ] || die "symlinks are refused: $f"
    [ -f "$f" ] || die "not a regular file: $f"
    [ -s "$f" ] || die "missing or empty file: $f"
    # No ".." and no symlinked parent dir: the path must be its own resolved form.
    r=$(realpath -e -- "$f") || die "cannot resolve path: $f"
    [ "$r" = "$f" ] || die "not a plain path: $f"
done
HERE=$(cd "$(dirname "$0")" && pwd)
cd "$HERE"
# Values go in as one JSON document: never split or re-parsed by a shell.
EV=$(printf '{"vps_log_name":"%s","log_key_in":"%s","log_cert_in":"%s","vps_log_server":"%s","vps_log_server_name":"%s"}' \
    "$NAME" "$KEY" "$CERT" "$SRV" "$SRVNAME")
# shellcheck disable=SC2086
exec ansible-playbook -i localhost, $CHECK -e "$EV" log-sender-local.yml
