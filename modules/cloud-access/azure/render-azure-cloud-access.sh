#!/usr/bin/env bash
# Prints the az steps that give a service principal
# read-only (Reader) access. Never runs them (#1361).
# Usage: render-azure-cloud-access.sh CONFIG
# CONFIG: untracked file, see the .conf.example.
set -eu
die() { echo "render-azure-cloud-access: $*" >&2; exit 1; }
[ $# -eq 1 ] || die "usage: $0 CONFIG"
CONF=$1
[ ! -L "$CONF" ] || die "refusing symlink: $CONF"
[ -f "$CONF" ] || die "missing config: $CONF"
[ ! -L "$(dirname "$CONF")" ] || die "refusing symlink dir"
get() { # read KEY=value; no sourcing, no code run
  sed -n "s/^$1=//p" "$CONF" | head -n 1
}
TENANT_ID=$(get TENANT_ID)
SUBSCRIPTION_ID=$(get SUBSCRIPTION_ID)
SP_NAME=$(get SP_NAME)
CERT_FILE=$(get CERT_FILE)
guid='^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$'
printf '%s\n' "$TENANT_ID" | grep -Eq "$guid" ||
  die "TENANT_ID missing or not a GUID"
printf '%s\n' "$SUBSCRIPTION_ID" | grep -Eq "$guid" ||
  die "SUBSCRIPTION_ID missing or not a GUID"
printf '%s\n' "$SP_NAME" | grep -Eq '^[A-Za-z0-9._-]{1,64}$' ||
  die "SP_NAME missing or has odd characters"
printf '%s\n' "$CERT_FILE" | grep -Eq '^/[A-Za-z0-9._/-]+$' ||
  die "CERT_FILE must be an absolute plain path"
cat <<STEPS
# Azure read-only access: run these yourself,
# as an owner, in a trusted shell. Nothing here
# was run. No secret is created: the SP gets a
# certificate (public part only), no secret.
az login --tenant $TENANT_ID
az account set --subscription $SUBSCRIPTION_ID
# 1. Create the SP with the public cert. The
#    password is on by default, so turn it off:
az ad sp create-for-rbac --name $SP_NAME --cert @$CERT_FILE --create-password false
# (APP_ID = the appId printed by step 1.)
# 2. Reader at subscription scope, nothing else:
az role assignment create --assignee APP_ID --role Reader --scope /subscriptions/$SUBSCRIPTION_ID
# Tokens are valid up to 90 min and cannot be
# revoked early. See wiki/howto/azure-read-only-access.md.
STEPS
