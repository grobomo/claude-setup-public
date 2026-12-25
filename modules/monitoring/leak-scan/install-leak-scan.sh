#!/bin/sh
# install-leak-scan.sh v1
# Daily: gitleaks on the full history of every repo of OWNER
# with topic claude-created, the deny-list scanner on the
# public ones, and a file-mode check. Findings open one P1
# board card.
#
# Usage:  sh install-leak-scan.sh OWNER
#         Run as your normal user. Safe to re-run.
# Undo:
#   systemctl --user disable --now \
#     scan-all-repos-for-leaks.timer
# Screen text fits a 38-character-wide phone screen.
set -eu
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
fail() { box "PROBLEM:" "$@"; exit 1; }

OWNER=${1:-}
if [ -z "$OWNER" ]; then
  box "HOW TO RUN THIS SCRIPT" "" \
    "sh install-leak-scan.sh OWNER"; exit 2
fi
[ "$(id -u)" != 0 ] || fail "Run as your normal user."
HERE=$(cd "$(dirname "$0")" && pwd)
GH=${GH_BIN:-$HOME/.local/bin/gh}
[ -x "$GH" ] || GH=$(command -v gh || true)
[ -n "$GH" ] || fail "GitHub CLI (gh) not found."
"$GH" auth status >/dev/null 2>&1 || fail "gh is not logged in."
# #2964: deploy-main once passed 'install' as OWNER; the
# scan then listed no repos for days. Refuse an OWNER with
# no claude-created repo before writing anything.
N=$("$GH" repo list "$OWNER" --topic claude-created \
  --limit 1 --json name -q '.[].name' 2>/dev/null || true)
[ -n "$N" ] || fail "No claude-created repo" \
  "for owner: $OWNER" "Nothing written."
C=$HOME/.config/claude-setup
COMMS=$(sed -n 's/^COMMS_REPO=//p' "$C/comms-app.env" \
  2>/dev/null || true)

box "STEP 1 of 3: GITLEAKS (pinned)"
# Same version and hash as CI (decision 0021).
V=8.30.1
SHA=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
L=$HOME/.local/lib/claude-setup
mkdir -p "$L"
if "$L/gitleaks" version 2>/dev/null | grep -qx "$V"; then
  echo " kept: gitleaks $V"
else
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  F="gitleaks_${V}_linux_x64.tar.gz"
  U="https://github.com/gitleaks/gitleaks/releases/download"
  curl -fsSL --proto '=https' -o "$T/$F" "$U/v$V/$F" ||
    fail "Download failed."
  echo "$SHA  $T/$F" | sha256sum -c - >/dev/null ||
    { rm -rf "$T"; fail "Checksum mismatch: NOT installed."; }
  tar -xzf "$T/$F" -C "$T" gitleaks
  install -m 755 "$T/gitleaks" "$L/gitleaks"
  rm -rf "$T"
  echo " installed: $L/gitleaks $V"
fi

box "STEP 2 of 3: CONFIG AND UNITS"
mkdir -p "$C"; chmod 700 "$C"
( umask 077; printf 'REPO_OWNER=%s\nCOMMS_REPO=%s\n' \
  "$OWNER" "$COMMS" > "$C/leak-scan.env" )
chmod 600 "$C/leak-scan.env"
sh "$HERE/../security-checks/install-security-checks.sh" # folded timer (#1863)

box "STEP 3 of 3: FIRST RUN"
systemctl --user start security-checks.service || true
journalctl --user -u security-checks -n 8 \
  --no-pager -o cat
box "DONE. 'clean' above = no findings."
