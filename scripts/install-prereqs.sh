#!/usr/bin/env bash
# install-prereqs.sh: first cut (cards #1028, #1039; plan
# wiki/plans/install-prereqs.md, decision 0002).
# Installs what a fresh AlmaLinux 10 server needs, one step at a time.
# Modes:
#   --dry-run  print every command, run nothing, no sudo, no terminal
#   --check    verify only: PASS/FAIL per step, no changes, no sudo
#   (none)     really install; needs a terminal and sudo
# Not run for real yet: the real mode is untested on a server.
# Env (tests): OS_RELEASE=file, DNF_MAJOR=4|5 override detection.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
PKG_DIR="$HERE/../modules/system/packages"
OS_RELEASE=${OS_RELEASE:-/etc/os-release}
GH_REPO_URL=https://cli.github.com/packages/rpm/gh-cli.repo
GH_FPR1=2C6106201985B60E6C7AC87323F3D4EA75716059
GH_FPR2=7F38BBB59D064DBCB3D84D725612B36462313325
MODE=run

usage() { echo "Usage: $0 [--dry-run | --check]"; }
case "${1:-}" in
  "") ;;
  --dry-run) MODE=dry ;;
  --check) MODE=check ;;
  -h|--help) usage; exit 0 ;;
  *) usage >&2; exit 2 ;;
esac
[ $# -le 1 ] || { usage >&2; exit 2; }

pass=0; fail=0
ok()  { echo "PASS  $1"; pass=$((pass+1)); }
bad() { echo "FAIL  $1"; fail=$((fail+1)); }
die() { echo "ERROR: $1" >&2; exit 1; }

# do_cmd: print in dry-run, run otherwise. Only used by changing steps.
do_cmd() {
  if [ "$MODE" = dry ]; then echo "DRY   $*"; else "$@"; fi
}

# --- step 0: preflight -------------------------------------------------
preflight() {
  [ -r "$OS_RELEASE" ] || die "cannot read $OS_RELEASE"
  local id ver
  # shellcheck disable=SC1090
  id=$(. "$OS_RELEASE"; echo "${ID:-}")
  # shellcheck disable=SC1090
  ver=$(. "$OS_RELEASE"; echo "${VERSION_ID:-}")
  case "$id" in
    almalinux|rhel|rocky|centos) ;;
    *) die "needs an EL distro (AlmaLinux 10); found '$id'" ;;
  esac
  [ "${ver%%.*}" = 10 ] || die "needs EL 10; found '$ver'"
  [ "$(id -u)" != 0 ] || die "do not run as root; run as a normal user"
  if [ "$MODE" = run ]; then
    [ -t 0 ] || die "needs a terminal (sudo and gh login prompt)"
    sudo -v || die "sudo failed"
  fi
  ok "0 preflight: $id $ver, not root"
}

# --- step 1: dnf 4 or 5 ------------------------------------------------
detect_dnf() {
  if [ -n "${DNF_MAJOR:-}" ]; then :
  elif command -v dnf >/dev/null 2>&1; then
    DNF_MAJOR=$(dnf --version 2>/dev/null | sed -n '1s/^\([0-9]*\)\..*/\1/p')
  else
    [ "$MODE" = run ] && die "dnf not found"
    DNF_MAJOR=unknown
  fi
  case "$DNF_MAJOR" in
    4|5|unknown) ok "1 dnf major version: $DNF_MAJOR" ;;
    *) die "unexpected dnf version '$DNF_MAJOR'" ;;
  esac
}

# --- steps 1b-6 (sudo) -------------------------------------------------
pkgs_base="git podman tmux tar man-db man-pages"
pkgs_dev="ShellCheck gnupg2 git-core"

step_upgrade() { do_cmd sudo dnf upgrade -y; }

step_base() {
  # Existing piece: installs podman, man pages, reinstalls cited pkgs.
  do_cmd sudo sh "$PKG_DIR/install-podman-and-man-pages.sh"
  do_cmd sudo dnf install -y git tmux tar "dnf-command(config-manager)"
}

step_dev_tools() {
  # Existing piece (decision 0018): EPEL + ShellCheck, gnupg2, git-core.
  # It keeps its own checks (root, dnf, gpgcheck=1 in epel.repo).
  do_cmd sudo sh "$PKG_DIR/install-dev-tools.sh"
}

step_gh_repo() {
  if [ "$DNF_MAJOR" = 5 ]; then
    do_cmd sudo dnf config-manager addrepo --from-repofile="$GH_REPO_URL"
  else
    do_cmd sudo dnf config-manager --add-repo "$GH_REPO_URL"
  fi
}

step_gh_install() {
  # No -y: the user compares the key fingerprint with the official ones.
  echo "gh signing key fingerprints (compare at the dnf prompt):"
  echo "  $GH_FPR1"
  echo "  $GH_FPR2"
  do_cmd sudo dnf install gh
}

step_linger() { do_cmd sudo loginctl enable-linger "${USER:-$(id -un)}"; }

# --- step 7: gh login (no sudo) ----------------------------------------
step_gh_login() {
  do_cmd gh auth login --hostname github.com --git-protocol https --web --scopes workflow
}

# --- verification (used by --check and after a real run) --------------
verify() {
  local p u rc
  # 1b: dnf check-update exits 0 = none, 100 = pending, else error
  # (man dnf, check-update). No sudo needed to read.
  rc=0; dnf -q check-update >/dev/null 2>&1 || rc=$?
  case "$rc" in
    0) ok "1b no updates pending" ;;
    100) bad "1b no updates pending (updates available)" ;;
    *) bad "1b no updates pending (dnf check-update error $rc)" ;;
  esac
  # 3: man pages restored (decision 0003)
  if [ -n "$(man -w sshd_config 2>/dev/null)" ]; then
    ok "3 man page sshd_config"; else bad "3 man page sshd_config"; fi
  for p in $pkgs_base gh $pkgs_dev; do
    if rpm -q "$p" >/dev/null 2>&1; then ok "pkg $p"; else bad "pkg $p"; fi
  done
  if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    ok "gh logged in"; else bad "gh logged in"; fi
  u=${USER:-$(id -un)}
  if [ "$(loginctl show-user "$u" -p Linger 2>/dev/null)" = Linger=yes ]; then
    ok "linger enabled"; else bad "linger enabled"; fi
}

preflight
detect_dnf
if [ "$MODE" = check ]; then
  verify
else
  step_upgrade
  step_base
  step_dev_tools
  step_gh_repo
  step_gh_install
  step_linger
  step_gh_login
  [ "$MODE" = dry ] || verify
fi
echo "---"
echo "mode $MODE: passed $pass, failed $fail"
[ "$fail" -eq 0 ]
