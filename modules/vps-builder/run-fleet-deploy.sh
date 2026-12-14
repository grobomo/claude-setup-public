#!/bin/sh
# Run site.yml against the fleet from CI (#68 fleet plan, step b).
# Called by .github/workflows/deploy-fleet.yml inside the job that
# the "fleet" environment gates (the user approves each run).
# Everything private comes from environment secrets, via env vars:
#   FLEET_INVENTORY      inventory YAML (hosts, users)       required
#   FLEET_KNOWN_HOSTS    pinned host keys (known_hosts)      required
#   FLEET_SSH_KEY        admin private key (step c)          required
#   FLEET_CLAUDE_RO_PUB  claude-ro public key                optional
#   FLEET_WORKER_CTL_PUB worker control key (#319)           optional
#   FLEET_LOG_CA_CERT    log CA cert (PEM), tag log_forward  optional
#   FLEET_LOG_CA_KEY     log CA key (PEM); both or neither   optional
# Run choices (workflow inputs; validated, never eval'd):
#   FLEET_TAGS   comma list of role tags, e.g. claude_ro     required
#   FLEET_LIMIT  host pattern (letters, digits, - _ . ,)     optional
#   FLEET_CHECK  "true" = dry run (--check, no --diff)         default true
# ANSIBLE_PLAYBOOK overrides the command (tests use a fake).
# Exit: 0 ok, 2 bad input or missing secret, else ansible's code.
set -eu

die() { echo "run-fleet-deploy: $*" >&2; exit 2; }

need() {
    eval "v=\${$1:-}"
    [ -n "$v" ] || die "$1 is empty (set the fleet environment secret)"
}
need FLEET_INVENTORY
need FLEET_KNOWN_HOSTS
need FLEET_SSH_KEY
need FLEET_TAGS

# Allow-lists, so an input can never become an option or a shell word.
printf '%s' "$FLEET_TAGS" | grep -Eqx '[a-z_]+(,[a-z_]+)*' ||
    die "FLEET_TAGS must look like tag1,tag2 (a-z and _)"
LIMIT=${FLEET_LIMIT:-}
if [ -n "$LIMIT" ]; then
    printf '%s' "$LIMIT" | grep -Eqx '[A-Za-z0-9_.-]+(,[A-Za-z0-9_.-]+)*' ||
        die "FLEET_LIMIT must be host names, comma separated"
fi
if [ -n "${FLEET_LOG_CA_CERT:-}" ] || [ -n "${FLEET_LOG_CA_KEY:-}" ]; then
    if [ -z "${FLEET_LOG_CA_CERT:-}" ] || [ -z "${FLEET_LOG_CA_KEY:-}" ]; then
        die "set both FLEET_LOG_CA_CERT and FLEET_LOG_CA_KEY, or neither"
    fi
fi
case ${FLEET_CHECK:-true} in
    # No --diff: CI logs are public, and diffs print file contents
    # (authorized_keys holds from="<builder address>").
    true) CHECK="--check" ;;
    false) CHECK="" ;;
    *) die "FLEET_CHECK must be true or false" ;;
esac

# Private files: mode 0600 in a 0700 dir, removed on any exit.
umask 077
D=$(mktemp -d)
AGENT_PID=""
cleanup() {
    [ -z "$AGENT_PID" ] || kill "$AGENT_PID" 2>/dev/null || true
    rm -rf "$D"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

printf '%s\n' "$FLEET_INVENTORY" > "$D/inventory.yml"
printf '%s\n' "$FLEET_KNOWN_HOSTS" > "$D/known_hosts"
grep -q '[^[:space:]]' "$D/known_hosts" || die "FLEET_KNOWN_HOSTS has no lines"

# Public CI log (#68): ask the runner to mask every host address
# before anything can print one. Sources: known_hosts host fields
# (not hashed |1| ones), inventory ansible_host values, and any
# IPv4 in the inventory. Only on GitHub, so a local run prints none.
list_host_addresses() {
    awk '!/^[[:space:]]*(#|$)/ {
        f = ($1 ~ /^@/) ? $2 : $1
        if (f ~ /^\|/) next
        n = split(f, a, ",")
        for (i = 1; i <= n; i++) {
            h = a[i]; sub(/^\[/, "", h); sub(/\]:[0-9]+$/, "", h); print h
        }
    }' "$D/known_hosts"
    sed -n "s/.*ansible_host[[:space:]]*[:=][[:space:]]*[\"']\{0,1\}\([^\"' ,}]*\).*/\1/p" \
        "$D/inventory.yml"
    grep -Eo '([0-9]{1,3}\.){3}[0-9]{1,3}' "$D/inventory.yml" || true
}
if [ "${GITHUB_ACTIONS:-}" = true ]; then
    list_host_addresses | sort -u | while IFS= read -r h; do
        [ -z "$h" ] || echo "::add-mask::$h"
    done
fi

# Key goes to an agent, not to ansible's command line or a log.
eval "$(ssh-agent -s)" > /dev/null
AGENT_PID=$SSH_AGENT_PID
printf '%s\n' "$FLEET_SSH_KEY" | ssh-add - 2>/dev/null ||
    die "FLEET_SSH_KEY is not a usable private key"

EXTRA=""
if [ -n "${FLEET_CLAUDE_RO_PUB:-}" ]; then
    printf '%s\n' "$FLEET_CLAUDE_RO_PUB" > "$D/claude_ro.pub"
    EXTRA="vps_claude_ro_pubkey_file=$D/claude_ro.pub"
fi
if [ -n "${FLEET_WORKER_CTL_PUB:-}" ]; then
    printf '%s\n' "$FLEET_WORKER_CTL_PUB" > "$D/worker_ctl.pub"
    EXTRA="${EXTRA:+$EXTRA }vps_worker_ctl_pubkey_file=$D/worker_ctl.pub"
fi
LOGCA=""
if [ -n "${FLEET_LOG_CA_KEY:-}" ]; then
    printf '%s\n' "$FLEET_LOG_CA_CERT" > "$D/log-ca.crt"
    printf '%s\n' "$FLEET_LOG_CA_KEY" > "$D/log-ca.key"
    LOGCA=yes
fi

# Pinned host keys only: an unknown or changed key fails the run.
SSH_ARGS="-o StrictHostKeyChecking=yes -o UserKnownHostsFile=$D/known_hosts"

cd "$(dirname "$0")"
echo "run-fleet-deploy: tags=$FLEET_TAGS limit=${LIMIT:-all}" \
    "dry-run=${FLEET_CHECK:-true}"
# shellcheck disable=SC2086  # CHECK is two fixed words or empty
set -- ${ANSIBLE_PLAYBOOK:-ansible-playbook} site.yml \
    -i "$D/inventory.yml" --tags "$FLEET_TAGS" \
    --ssh-common-args "$SSH_ARGS" $CHECK
[ -z "$LIMIT" ] || set -- "$@" --limit "$LIMIT"
[ -z "$EXTRA" ] || set -- "$@" -e "$EXTRA"
[ -z "$LOGCA" ] || set -- "$@" -e "vps_log_ca_cert_src=$D/log-ca.crt" \
    -e "vps_log_ca_key_src=$D/log-ca.key"
"$@"
