#!/bin/sh
# Sign one host's log certificate request (#68 log forwarding).
# Called by .github/workflows/sign-log-cert.yml inside the job that
# the "fleet" environment gates (the user approves each run), so the
# CA key never leaves GitHub. Same shape as run-fleet-deploy.sh.
# Env (secrets and workflow inputs; validated, never eval'd):
#   FLEET_LOG_CA_CERT  log CA cert (PEM)                  required
#   FLEET_LOG_CA_KEY   log CA key (PEM)                   required
#   LOG_NAME           host name for the cert (DNS)       required
#   LOG_CSR_B64        the request, base64 on ONE line    required
# Output: the signed cert (PEM) on stdout; nothing else on stdout.
# The cert has the same fields as the vps_log_cert role makes:
# SAN = LOG_NAME, client + server use, not a CA. Whatever the
# request asks for (names, CA:TRUE) is ignored.
# Exit: 0 ok, 2 bad input or missing secret, else openssl's code.
set -eu

die() { echo "sign-log-cert: $*" >&2; exit 2; }
need() {
    eval "v=\${$1:-}"
    [ -n "$v" ] || die "$1 is empty"
}
need FLEET_LOG_CA_CERT
need FLEET_LOG_CA_KEY
need LOG_NAME
need LOG_CSR_B64

# Allow-list: the name goes into a cert and a file, never a shell.
printf '%s' "$LOG_NAME" | grep -Eqx '[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?' ||
    die "LOG_NAME must be a host name (letters, digits, - and .)"
# Length and characters checked without a huge regex (grep is slow on {1,8000}).
if [ "${#LOG_CSR_B64}" -gt 8000 ] ||
    [ -n "$(printf '%s' "$LOG_CSR_B64" | tr -d 'A-Za-z0-9+/=')" ]; then
    die "LOG_CSR_B64 must be base64 on one line (max 8000 chars)"
fi

umask 077
D=$(mktemp -d)
trap 'rm -rf "$D"' EXIT
trap 'exit 1' INT TERM

printf '%s\n' "$FLEET_LOG_CA_CERT" > "$D/ca.crt"
printf '%s\n' "$FLEET_LOG_CA_KEY" > "$D/ca.key"
printf '%s' "$LOG_CSR_B64" | base64 -d > "$D/req.csr" 2>/dev/null ||
    die "LOG_CSR_B64 is not valid base64"

# The request must be well formed and signed by its own key
# (proves the sender holds the key). Its key must be EC or RSA >= 2048.
openssl req -in "$D/req.csr" -noout -verify >/dev/null 2>&1 ||
    die "the request is not a valid, self-signed CSR"
openssl req -in "$D/req.csr" -noout -text > "$D/req.txt" 2>/dev/null ||
    die "cannot read the request"
if grep -q 'Public Key Algorithm: rsaEncryption' "$D/req.txt"; then
    bits=$(sed -n 's/.*Public-Key: (\([0-9]*\) bit).*/\1/p' "$D/req.txt" | head -n 1)
    [ "${bits:-0}" -ge 2048 ] || die "RSA key must be at least 2048 bits"
elif ! grep -q 'Public Key Algorithm: id-ecPublicKey' "$D/req.txt"; then
    die "the request key must be EC or RSA"
fi
# The CA key must match the CA cert, or the cert would not verify.
[ "$(openssl x509 -in "$D/ca.crt" -noout -pubkey)" = \
  "$(openssl pkey -in "$D/ca.key" -pubout)" ] ||
    die "FLEET_LOG_CA_KEY does not match FLEET_LOG_CA_CERT"

cat > "$D/ext" <<X
subjectAltName=DNS:$LOG_NAME
extendedKeyUsage=serverAuth,clientAuth
keyUsage=digitalSignature
basicConstraints=CA:FALSE
X
# -days: the same 365 as the role default (vps_log_cert_days).
openssl x509 -req -in "$D/req.csr" -CA "$D/ca.crt" -CAkey "$D/ca.key" \
    -days "${LOG_DAYS:-365}" -sha256 -extfile "$D/ext" 2>/dev/null ||
    die "openssl could not sign (bad CA files?)"
