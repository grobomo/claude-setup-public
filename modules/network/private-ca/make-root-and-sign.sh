#!/bin/sh
# Run on the PHONE in iSH (decision 0046), not on the server.
# First run: makes the root CA key (passphrase-locked) and cert.
# Every run: signs the server's intermediate request.
# The root KEY never leaves this folder.
# Usage: sh make-root-and-sign.sh SUBNET MASK < int.csr
#   e.g. sh make-root-and-sign.sh 203.0.113.0 255.255.255.0
# Prints int.crt then root.crt (both public) to paste back.
# Name constraints (RFC 5280 4.2.1.10): DNS .internal and the VPN
# subnet only; both forms present, so neither is left open.
set -eu
[ $# = 2 ] || { echo "usage: $0 SUBNET MASK < int.csr" >&2; exit 2; }
NET=$1 MASK=$2
D=${ROOT_CA_DIR:-$HOME/root-ca}
mkdir -p "$D"; chmod 700 "$D"; cd "$D"
umask 077
cat > int.csr
openssl req -in int.csr -noout -verify 2>/dev/null \
  || { echo "not a valid signing request" >&2; exit 3; }
if [ ! -f root.key ]; then
  echo "New root key: choose a passphrase (keep it safe)." >&2
  openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 \
    -aes256 -out root.key ${ROOT_PASS:+-pass env:ROOT_PASS}
  openssl req -x509 -new -key root.key -sha256 -days 3650 \
    ${ROOT_PASS:+-passin env:ROOT_PASS} \
    -subj "/CN=Private VPN Root CA" \
    -addext "basicConstraints=critical,CA:true" \
    -addext "keyUsage=critical,keyCertSign,cRLSign" \
    -addext "nameConstraints=critical,permitted;DNS:.internal,permitted;IP:$NET/$MASK" \
    -out root.crt
fi
cat > int.ext <<X
basicConstraints=critical,CA:true,pathlen:0
keyUsage=critical,keyCertSign,cRLSign
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid
X
openssl x509 -req -in int.csr -CA root.crt -CAkey root.key \
  ${ROOT_PASS:+-passin env:ROOT_PASS} \
  -days 365 -sha256 -extfile int.ext -out int.crt
cat int.crt root.crt
