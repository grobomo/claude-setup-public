#!/bin/sh
# Real test of install-dev-tools.sh: installs packages. Run as root in a
# throwaway container only (CI). Usage: sh tests/test_install_dev_tools.sh
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
[ "$(id -u)" = 0 ] || { echo "FATAL: root in a container/CI only"; exit 1; }
[ -f /.dockerenv ] || [ -f /run/.containerenv ] || [ "${CI:-}" = true ] || { echo "FATAL: container/CI only"; exit 1; }
HERE=$(cd "$(dirname "$0")/.." && pwd)
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
# Forced v2 path on the normal image: make its extras repo look like the
# x86_64_v2 build (which hardcodes arch=x86_64_v2 in its repo files).
if [ "${FORCE_ALTARCH:-}" = 1 ]; then
  # the extras stanza exactly as on the v2 build (2026-12-07)
  X=/etc/yum.repos.d/almalinux-extras.repo
  sed -i '/^\[extras\]/,/^$/d' "$X"
  printf '[extras]\nname=AlmaLinux $releasever - Extras\nmirrorlist=https://mirrors.almalinux.org/mirrorlist/$releasever/extras?arch=x86_64_v2\nenabled=1\ngpgcheck=1\ngpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-AlmaLinux-10\n\n' >> "$X"
  dnf -q makecache --repo extras >/dev/null 2>&1
  dnf -q repoquery --repo extras epel-release-almalinux-altarch | grep -q . || { echo "FATAL: v2 extras repo not usable:"; cat "$X"; exit 1; }
fi
out=$(sh "$HERE/install-dev-tools.sh" 2>&1); rc=$?
printf '%s\n' "$out" | tail -6
R=/etc/yum.repos.d/epel.repo
check "1 runs ok" '[ $rc -eq 0 ]'
check "2 shellcheck works" 'printf "#!/bin/sh\necho \$x\n" > /tmp/t.sh; shellcheck -s sh /tmp/t.sh >/dev/null 2>&1; [ $? -eq 1 ]'
check "3 gpg and git work" 'gpg --version >/dev/null && git --version >/dev/null'
check "4 epel: gpgcheck on, countme off" 'grep -q "^gpgcheck=1" $R && ! grep -q "^countme=1" $R'
if [ "${FORCE_ALTARCH:-}" = 1 ] || rpm -q almalinux-release | grep -q x86_64_v2; then
  check "5 v2 build: pinned to the minor branch, not 10s" 'grep -q "^baseurl=.*/\$releasever_major.\$releasever_minor/" $R && ! grep -q "stream:+s" $R'
fi
before=$(cksum < "$R")
out=$(sh "$HERE/install-dev-tools.sh" 2>&1); rc=$?
check "6 second run: ok, epel.repo unchanged (idempotent)" '[ $rc -eq 0 ] && [ "$(cksum < "$R")" = "$before" ]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
