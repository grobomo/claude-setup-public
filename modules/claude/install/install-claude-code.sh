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
# 4. After a package install: a native copy at ~/.local/bin/claude (of
#    $SUDO_USER, else $HOME) is renamed claude-native so it cannot win in
#    PATH, and DISABLE_AUTOUPDATER=1 is added to its settings.json env
#    (only if absent; a bad settings.json is left alone). Idempotent.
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
    -h|--help) sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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

# After a package install, retire a leftover native copy (#878).
# The files are the user's, so every step on them runs as that user,
# never as root (a root script must not touch user-owned paths: a
# symlink the user plants would make root chown or truncate any file).
# With no SUDO_USER (plain root) only root's own home is checked.
retire_script() {
  cat > "$T/retire.sh" <<'EOS'
say() { echo "install-claude-code: $*"; }
uh=$1
nb=$uh/.local/bin
if [ -e "$nb/claude" ] || [ -L "$nb/claude" ]; then
  if [ -e "$nb/claude-native" ] || [ -L "$nb/claude-native" ]; then
    say "WARNING: $nb/claude and claude-native both exist; left as is (the native claude may win in PATH)"
  else
    mv "$nb/claude" "$nb/claude-native" && say "native copy renamed to $nb/claude-native"
  fi
fi
[ -e "$nb/claude-native" ] || [ -L "$nb/claude-native" ] || exit 0
command -v python3 >/dev/null 2>&1 || { say "WARNING: python3 missing; set DISABLE_AUTOUPDATER=1 in $uh/.claude/settings.json by hand"; exit 0; }
mkdir -p "$uh/.claude"
python3 -I -c '
import json, os, sys, tempfile
p = sys.argv[1]
if os.path.islink(p):
  print("install-claude-code: WARNING: %s is a symlink; left alone, set DISABLE_AUTOUPDATER=1 by hand" % p)
  sys.exit(0)
try:
  d = json.load(open(p)) if os.path.exists(p) else {}
  env = d.setdefault("env", {})
  if not isinstance(d, dict) or not isinstance(env, dict):
      raise ValueError("unexpected layout")
except (ValueError, OSError, AttributeError):
  print("install-claude-code: WARNING: %s is not usable JSON; set DISABLE_AUTOUPDATER=1 by hand" % p)
  sys.exit(0)
if "DISABLE_AUTOUPDATER" in env:
  sys.exit(0)
env["DISABLE_AUTOUPDATER"] = "1"
# a fresh unique file (O_EXCL): a planted settings.json.tmp is never opened
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(p), prefix=".settings-")
with os.fdopen(fd, "w") as f:
  json.dump(d, f, indent=2); f.write("\n")
os.replace(tmp, p)
print("install-claude-code: DISABLE_AUTOUPDATER=1 set in " + p)
' "$uh/.claude/settings.json"
exit 0
EOS
  chmod 755 "$T" "$T/retire.sh"
}

retire_native() {
  uh=$HOME; su_=""
  if [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ]; then
    su_=$SUDO_USER
    uh=$(getent passwd "$su_" | cut -d: -f6)
  fi
  if [ -z "$uh" ] || [ ! -d "$uh" ]; then
    say "no home directory found: native copy not checked"
    return 0
  fi
  retire_script
  if is_root && [ -n "$su_" ]; then
    runuser -u "$su_" -- sh "$T/retire.sh" "$uh"
  else
    sh "$T/retire.sh" "$uh"
  fi
  return 0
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
  retire_native
else
  say "package install via $FAM failed"
fi
if [ -z "$WAY" ]; then
  native || { say "FAILED: no install method worked"; exit 1; }
  WAY="native installer"
fi
say "installed via $WAY: $(claude --version 2>/dev/null || echo 'claude not on PATH yet; open a new shell')"
