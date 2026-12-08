#!/bin/sh
# install-claude-code.sh: install Claude Code from Anthropic's signed
# package repository (dnf, apt or apk), falling back to the claude.ai
# native installer. Plan: wiki/plans/claude-code-package-install.md (#40).
# Source: https://code.claude.com/docs/en/setup ("Install with Linux
# package managers"; read 2026-12-07).
#
#   install-claude-code.sh [--channel stable|latest] [--native]
#
# 1. OS from /etc/os-release: dnf family (fedora rhel centos almalinux
#    rocky), apt family (debian ubuntu), alpine. Others: fallback.
# 2. Package path (needs root): download the signing key, REQUIRE the
#    published fingerprint (mismatch = stop, no fallback: that smells of
#    tampering), add the repo, install claude-code.
# 3. Fallback (package install failed, OS unknown, not root, --native):
#    download https://claude.ai/install.sh to a file (never piped), log
#    its sha256, run it (as $SUDO_USER when run with sudo), then check
#    the binary with verify-claude-code-install.sh.
# Exit: 0 installed, 1 failed, 2 usage, 4 key fingerprint mismatch.
# Env (tests): OS_RELEASE, ROOT (prefix for /etc), CLAUDE_DL_BASE,
#   INSTALLER_URL, CLAUDE_KEY_FPR, VERIFY_CMD, ASSUME_ROOT=1|0.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
FPR=${CLAUDE_KEY_FPR:-31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE}
BASE=${CLAUDE_DL_BASE:-https://downloads.claude.ai}
INSTALLER_URL=${INSTALLER_URL:-https://claude.ai/install.sh}
OSR=${OS_RELEASE:-/etc/os-release}
R=${ROOT:-}
VERIFY=${VERIFY_CMD:-$HERE/verify-claude-code-install.sh}
CH=stable; NATIVE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --channel) CH=${2:-}; shift 2 || { echo "usage: --channel stable|latest" >&2; exit 2; } ;;
    --native) NATIVE=1; shift ;;
    -h|--help) sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
  esac
done
case "$CH" in stable|latest) ;; *) echo "channel must be stable or latest" >&2; exit 2 ;; esac
say() { echo "install-claude-code: $*"; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM

is_root() {
  case "${ASSUME_ROOT:-}" in 1) return 0 ;; 0) return 1 ;; esac
  [ "$(id -u)" = 0 ]
}

family() {
  [ -r "$OSR" ] || { echo unknown; return; }
  # read, never source: the file is data, not code
  ids=$(sed -n 's/^ID=//p; s/^ID_LIKE=//p' "$OSR" | tr -d "\"'" | tr '\n' ' ')
  for i in $ids; do
    case "$i" in
      fedora|rhel|centos|almalinux|rocky) echo dnf; return ;;
      debian|ubuntu) echo apt; return ;;
      alpine) echo apk; return ;;
    esac
  done
  echo unknown
}

# Download the signing key and require the fingerprint. Exit 4 on mismatch.
get_key() {
  curl -fsSL "$BASE/keys/claude-code.asc" -o "$T/key.asc" || { say "key download failed"; return 1; }
  got=$(gpg --show-keys --with-colons "$T/key.asc" 2>/dev/null | awk -F: '/^fpr/ {print $10}')
  if [ "$got" != "$FPR" ]; then
    say "STOP: signing key fingerprint is '$got', expected $FPR. Not installing (possible tampering)."
    exit 4
  fi
  say "signing key ok ($FPR)"
}

pkg_dnf() {
  get_key || return 1
  rpm --import "$T/key.asc" || return 1
  mkdir -p "$R/etc/yum.repos.d"
  cat > "$R/etc/yum.repos.d/claude-code.repo" <<EOF
[claude-code]
name=Claude Code
baseurl=$BASE/claude-code/rpm/$CH
enabled=1
gpgcheck=1
gpgkey=$BASE/keys/claude-code.asc
EOF
  dnf -y install claude-code
}

pkg_apt() {
  get_key || return 1
  mkdir -p "$R/etc/apt/keyrings" "$R/etc/apt/sources.list.d"
  cp "$T/key.asc" "$R/etc/apt/keyrings/claude-code.asc"
  echo "deb [signed-by=/etc/apt/keyrings/claude-code.asc] $BASE/claude-code/apt/$CH $CH main" \
    > "$R/etc/apt/sources.list.d/claude-code.list"
  apt-get update && apt-get install -y claude-code
}

pkg_apk() {
  # The docs publish no fingerprint for the apk RSA key; it is fetched
  # over HTTPS only. Said here so nobody assumes it was checked.
  mkdir -p "$R/etc/apk/keys"
  curl -fsSL "$BASE/keys/claude-code.rsa.pub" -o "$R/etc/apk/keys/claude-code.rsa.pub" || return 1
  say "apk key fetched over HTTPS (no published fingerprint to check)"
  grep -qx "$BASE/claude-code/apk/$CH" "$R/etc/apk/repositories" 2>/dev/null \
    || echo "$BASE/claude-code/apk/$CH" >> "$R/etc/apk/repositories"
  apk add bash claude-code
}

native() {
  say "fallback: claude.ai native installer"
  curl -fsSL "$INSTALLER_URL" -o "$T/install.sh" || { say "installer download failed"; return 1; }
  say "installer sha256 $(sha256sum "$T/install.sh" | cut -d' ' -f1) (saved, not piped)"
  chmod 755 "$T" "$T/install.sh"
  if is_root && [ -n "${SUDO_USER:-}" ] && [ "${SUDO_USER}" != root ]; then
    runuser -u "$SUDO_USER" -- bash "$T/install.sh" || return 1
    # root's PATH lacks the user's ~/.local/bin: verify that binary itself
    ub=$(getent passwd "$SUDO_USER" | cut -d: -f6)/.local/bin/claude
    "$VERIFY" "$(readlink -f "$ub")"; v=$?
  else
    bash "$T/install.sh" || return 1
    "$VERIFY"; v=$?
  fi
  case $v in
    0) say "binary verified against the signed manifest" ;;
    3) say "could not reach the manifest to verify (network); check later: $VERIFY" ;;
    *) say "binary NOT verified (exit $v)"; return 1 ;;
  esac
}

FAM=$(family); WAY=""
if [ -n "$NATIVE" ]; then
  say "--native: skipping the package repository"
elif [ "$FAM" = unknown ]; then
  say "OS not recognised ($OSR): no package repository"
elif ! is_root; then
  say "package path ($FAM) needs root; rerun with sudo to use it"
elif "pkg_$FAM"; then
  WAY="$FAM package ($CH channel)"
else
  say "package install via $FAM failed"
fi
if [ -z "$WAY" ]; then
  native || { say "FAILED: no install method worked"; exit 1; }
  WAY="native installer"
fi
say "installed via $WAY: $(claude --version 2>/dev/null || echo 'claude not on PATH yet; open a new shell')"
