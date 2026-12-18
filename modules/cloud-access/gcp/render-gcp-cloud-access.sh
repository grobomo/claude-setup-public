#!/usr/bin/env bash
# render-gcp-cloud-access.sh: print the gcloud steps for read-only GCP access
# by X.509 workload identity federation (card #1362, plan
# wiki/plans/cloud-credentials.md phase 3a, howto wiki/howto/gcp-read-only-access.md).
#
# It only PRINTS commands. It never runs gcloud and never reads a key or cert.
# The owner reads the output and runs the steps in their own shell.
#
# Config file (default ~/.config/claude-setup/gcp-cloud-access.conf, or
# $GCP_CLOUD_ACCESS_CONFIG): KEY=VALUE lines, read as text, never sourced.
# Untracked: it must not sit inside a git work tree that tracks it. Keys, all required:
#   GCP_PROJECT_ID, GCP_PROJECT_NUMBER, POOL_ID, PROVIDER_ID,
#   SERVICE_ACCOUNT_ID (the part before @), CERT_SUBJECT_CN (leaf cert CN),
#   TRUST_ANCHOR_PEM (path to the CA certificate, public part only)
# Optional: CLIENT_CERT_PATH, CLIENT_KEY_PATH (default: the helper-user paths
# placeholders below; the real install is card #1359).
# Exit: 0 printed; 2 config missing, a symlink, or a bad value.
set -euo pipefail

CONFIG=${GCP_CLOUD_ACCESS_CONFIG:-${HOME:?}/.config/claude-setup/gcp-cloud-access.conf}
ROLE=roles/browser   # resource tree only; see the howto for why not roles/viewer
LIFETIME=3600        # SA token seconds, asked for explicitly

die() { echo "render-gcp-cloud-access: $*" >&2; exit 2; }

[ -L "$CONFIG" ] && die "config is a symlink, refused: $CONFIG"
[ -f "$CONFIG" ] || die "config missing: $CONFIG (copy gcp-cloud-access.conf.example and fill it in)"
[ -L "$(dirname "$CONFIG")" ] && die "config directory is a symlink, refused"

declare -A V
while IFS= read -r line || [ -n "$line" ]; do
  case $line in ''|'#'*) continue ;; esac
  case $line in [A-Z_]*=*) ;; *) die "bad line (want KEY=VALUE): ${line:0:40}" ;; esac
  V[${line%%=*}]=${line#*=}
done < "$CONFIG"

need() { [ -n "${V[$1]:-}" ] || die "missing key $1"; }
# Values go into printed shell commands: allow only safe characters.
check() { [[ ${V[$1]} =~ $2 ]] || die "bad value for $1 (allowed: $3)"; }
for k in GCP_PROJECT_ID GCP_PROJECT_NUMBER POOL_ID PROVIDER_ID SERVICE_ACCOUNT_ID CERT_SUBJECT_CN TRUST_ANCHOR_PEM; do need "$k"; done
check GCP_PROJECT_ID '^[a-z][a-z0-9-]{4,28}[a-z0-9]$' 'a-z 0-9 -, 6-30 chars'
check GCP_PROJECT_NUMBER '^[0-9]{1,20}$' 'digits'
check POOL_ID '^[a-z0-9][a-z0-9-]{2,30}[a-z0-9]$' 'a-z 0-9 -, 4-32 chars'
check PROVIDER_ID '^[a-z0-9][a-z0-9-]{2,30}[a-z0-9]$' 'a-z 0-9 -, 4-32 chars'
check SERVICE_ACCOUNT_ID '^[a-z][a-z0-9-]{4,28}[a-z0-9]$' 'a-z 0-9 -, 6-30 chars'
check CERT_SUBJECT_CN '^[A-Za-z0-9._-]{1,64}$' 'A-Za-z 0-9 . _ -'
check TRUST_ANCHOR_PEM '^[A-Za-z0-9._/~-]{1,200}$' 'path characters only'
CERT=${V[CLIENT_CERT_PATH]:-/PATH/TO/leaf.crt}
KEY=${V[CLIENT_KEY_PATH]:-/PATH/TO/leaf.key}
check_opt() { [[ $1 =~ ^[A-Za-z0-9._/~-]{1,200}$ ]] || die "bad path: ${1:0:40}"; }
check_opt "$CERT"; check_opt "$KEY"

P=${V[GCP_PROJECT_ID]}; N=${V[GCP_PROJECT_NUMBER]}; POOL=${V[POOL_ID]}; PROV=${V[PROVIDER_ID]}
SA=${V[SERVICE_ACCOUNT_ID]}@$P.iam.gserviceaccount.com
CN=${V[CERT_SUBJECT_CN]}; ANCHOR=${V[TRUST_ANCHOR_PEM]}
PRINCIPAL="principal://iam.googleapis.com/projects/$N/locations/global/workloadIdentityPools/$POOL/subject/$CN"

cat <<OUT
# GCP read-only access by X.509 federation. Printed by render-gcp-cloud-access.sh.
# NOTHING HAS BEEN RUN. Review each step, then run it yourself, in order.
# Role: $ROLE (resource tree only). SA token lifetime: ${LIFETIME}s.

# --- 0. Check the CLI has the flag (no minimum version is documented) ---
gcloud iam workload-identity-pools create-cred-config --help | grep -q -- --credential-cert-path

# --- 1. Service account that Claude will impersonate ---
gcloud iam service-accounts create ${V[SERVICE_ACCOUNT_ID]} --project=$P --display-name="claude read-only"

# --- 2. Read-only role on the project ($ROLE only) ---
gcloud projects add-iam-policy-binding $P --member="serviceAccount:$SA" --role=$ROLE

# --- 3. Workload identity pool ---
gcloud iam workload-identity-pools create $POOL --project=$P --location=global --display-name="claude read-only"

# --- 4. Trust store file from the CA certificate (public part only) ---
ROOT_CERT=\$(sed 's/^[ ]*//' $ANCHOR | sed -z '\$ s/\\n\$//' | tr '\\n' '\$' | sed 's/\\\$/\\\\n/g')
printf 'trustStore:\\n  trustAnchors:\\n  - pemCertificate: "%s"\\n' "\$ROOT_CERT" > trust_store.yaml

# --- 5. X.509 provider: our CA is the trust anchor; only the leaf with this CN maps in ---
gcloud iam workload-identity-pools providers create-x509 $PROV --project=$P --location=global \\
  --workload-identity-pool=$POOL --trust-store-config-path=trust_store.yaml \\
  --attribute-mapping="google.subject=assertion.subject.dn.cn" \\
  --attribute-condition='assertion.subject.dn.cn=="$CN"'

# --- 6. Let that one federated subject impersonate the service account ---
gcloud iam service-accounts add-iam-policy-binding $SA --project=$P \\
  --role=roles/iam.workloadIdentityUser --member="$PRINCIPAL"

# --- 7. Credential config for the server (the cert and key stay with the helper user, #1359) ---
gcloud iam workload-identity-pools create-cred-config \\
  projects/$N/locations/global/workloadIdentityPools/$POOL/providers/$PROV \\
  --service-account=$SA --service-account-token-lifetime-seconds=$LIFETIME \\
  --credential-cert-path=$CERT --credential-cert-private-key-path=$KEY \\
  --output-file=gcp-cred-config.json

# --- Tests (plan phase 3): run as the federated identity ---
# gcloud auth login --cred-file=gcp-cred-config.json
# gcloud projects list                                  # expect: the project
# gcloud iam service-accounts create probe-denied --project=$P   # expect: PERMISSION_DENIED
# gcloud logging read 'protoPayload.authenticationInfo.principalEmail="$SA"' --project=$P --limit=5
#   (Admin Activity logs show the denied write; reads need Data Access logs, off by default)

# --- Revoke (tokens already issued live up to 1 h; wait 1 h) ---
# Remove the bindings first: that revokes access whatever the provider flags do.
# UNCONFIRMED: update-x509 --disabled is not shown in Google's docs (only update-aws/update-oidc).
# Check with: gcloud iam workload-identity-pools providers update-x509 --help
# Fallback if it is refused: providers delete (undelete works for 30 days).
gcloud iam service-accounts remove-iam-policy-binding $SA --project=$P --role=roles/iam.workloadIdentityUser --member="$PRINCIPAL"
gcloud projects remove-iam-policy-binding $P --member="serviceAccount:$SA" --role=$ROLE
gcloud iam workload-identity-pools providers update-x509 $PROV --project=$P --location=global --workload-identity-pool=$POOL --disabled
# fallback: gcloud iam workload-identity-pools providers delete $PROV --project=$P --location=global --workload-identity-pool=$POOL
OUT
