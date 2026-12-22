#!/usr/bin/env bash
# Test (#2029): the CI history scan reads only the checked-out ref.
# Uses the pinned gitleaks of .github/workflows/scan-for-leaks.yml
# (same version and SHA-256). Needs network once; SKIP if offline.
set -eu
V=8.30.1
SHA=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
# Read the opts from the workflow itself (no quotes inside, gl 1153),
# so the test fails if the workflow loses --log-opts (#2034).
W=$(dirname "$0")/../.github/workflows/scan-for-leaks.yml
OPTS=$(grep -- '--log-opts=' "$W" | head -n1 \
  | sed -n 's/.*--log-opts="\([^"]*\)".*/\1/p')
[ -n "$OPTS" ] || { echo "FAIL: no --log-opts in $W"; exit 1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
G=${GITLEAKS:-}
if [ -z "$G" ]; then
  F=gitleaks_${V}_linux_x64.tar.gz
  curl -fsSL --proto '=https' -o "$T/$F" \
    "https://github.com/gitleaks/gitleaks/releases/download/v$V/$F" \
    || { echo "SKIP: cannot download gitleaks"; exit 0; }
  echo "$SHA  $T/$F" | sha256sum -c - >/dev/null
  tar -xzf "$T/$F" -C "$T" gitleaks
  G=$T/gitleaks
fi
R=$T/repo; mkdir "$R"; cd "$R"
git init -q -b main
git config user.email t@example.invalid; git config user.name t
echo base > a.txt; git add a.txt; git commit -qm base
# fake key, built from pieces so this file itself is clean
B="MIIEowIBAAKCAQEA$(printf 'x%.0s' $(seq 1 70))"
mkkey() { printf -- '-----%s RSA PRIVATE KEY-----\n%s\n%s\n-----END RSA PRIVATE KEY-----\n' BEGIN "$B" "$B" > "$1"; }
scan() { "$G" git --no-banner --redact --exit-code 1 \
  --log-opts="$OPTS" . >/dev/null 2>&1; }
git checkout -q -b other; mkkey k.pem; git add k.pem
git commit -qm "leak on other branch"; git checkout -q main
fail=0
if scan; then echo "ok: (a) leak on another branch ignored"
else echo "FAIL: (a) other branch's leak failed the HEAD scan"; fail=1; fi
git checkout -q -b pr; mkkey own.pem; git add own.pem
git commit -qm "leak in own commits"
if scan; then echo "FAIL: (b) own leak not found"; fail=1
else echo "ok: (b) leak in own commits fails"; fi
exit $fail
