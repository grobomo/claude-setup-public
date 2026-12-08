#!/bin/sh
# Verify an installed Claude Code binary against Anthropic's signed
# release manifest (docs: https://code.claude.com/docs/en/setup ,
# "Binary integrity and code signing").
#   verify-claude-code-install.sh [BINARY [VERSION]]
# BINARY: default = where `claude` on PATH points. VERSION: default =
# the file name under .../claude/versions/ (native installer layout).
# Steps: fetch key, require the published fingerprint; fetch
# manifest.json + .sig, require a good signature by that key; compare
# the binary's SHA256 with the manifest entry for this platform.
# Nothing is installed; a throwaway GPG home is used and deleted.
# Exit: 0 verified, 1 NOT verified (mismatch), 2 usage/missing tool,
#       3 could not download (network; try again later).
# Env: CLAUDE_DL_BASE (default https://downloads.claude.ai),
#      CLAUDE_KEY_FPR (trust anchor; tests only), CLAUDE_PLATFORM.
set -u
FPR=${CLAUDE_KEY_FPR:-31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE}
BASE=${CLAUDE_DL_BASE:-https://downloads.claude.ai}
for t in gpg curl sha256sum python3; do
  command -v "$t" >/dev/null || { echo "missing tool: $t" >&2; exit 2; }
done
BIN=${1:-}
if [ -z "$BIN" ]; then
  c=$(command -v claude) || { echo "claude not on PATH; pass BINARY" >&2; exit 2; }
  BIN=$(readlink -f "$c")
fi
[ -f "$BIN" ] || { echo "no such file: $BIN" >&2; exit 2; }
VER=${2:-}
if [ -z "$VER" ]; then
  case "$BIN" in */versions/*) VER=$(basename "$BIN") ;; esac
fi
case "$VER" in [0-9]*.[0-9]*.[0-9]*) ;; *) echo "unknown version; pass VERSION" >&2; exit 2 ;; esac
plat() {
  case "$(uname -s)" in Linux) os=linux ;; Darwin) os=darwin ;; *) return 1 ;; esac
  case "$(uname -m)" in x86_64|amd64) a=x64 ;; aarch64|arm64) a=arm64 ;; *) return 1 ;; esac
  m=""
  [ "$os" = linux ] && ldd --version 2>&1 | grep -qi musl && m=-musl
  echo "$os-$a$m"
}
P=${CLAUDE_PLATFORM:-$(plat)} || { echo "unsupported platform" >&2; exit 2; }
W=$(mktemp -d) || exit 2
trap 'rm -rf "$W"' EXIT INT TERM
mkdir -m 700 "$W/g"
G() { GNUPGHOME="$W/g" gpg --batch --no-tty "$@"; }
R="$BASE/claude-code-releases/$VER"
if ! { curl -fsSL -o "$W/key.asc" "$BASE/keys/claude-code.asc" &&
  curl -fsSL -o "$W/m.json" "$R/manifest.json" &&
  curl -fsSL -o "$W/m.sig" "$R/manifest.json.sig"; }; then
  echo "could not check: download failed ($R)"; exit 3
fi
G -q --import "$W/key.asc" 2>/dev/null
got=$(G --with-colons --fingerprint 2>/dev/null | awk -F: '/^fpr:/{print $10; exit}')
[ "$got" = "$FPR" ] || { echo "NOT VERIFIED: key fingerprint is not the published one"; exit 1; }
st=$(G --status-fd 1 --verify "$W/m.sig" "$W/m.json" 2>/dev/null)
if ! { echo "$st" | grep -q '^\[GNUPG:\] GOODSIG ' &&
  echo "$st" | awk '/^\[GNUPG:\] VALIDSIG /{print $NF}' | grep -qx "$FPR"; }; then
  echo "NOT VERIFIED: manifest signature is not good"; exit 1
fi
want=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["platforms"][sys.argv[2]]["checksum"])' "$W/m.json" "$P" 2>/dev/null)
have=$(sha256sum "$BIN" | cut -d' ' -f1)
if [ -z "$want" ] || [ "$want" != "$have" ]; then
  echo "NOT VERIFIED: SHA256 of $BIN differs from the signed manifest ($P)"; exit 1
fi
echo "verified: Claude Code $VER ($P), signed manifest, sha256 $have"
