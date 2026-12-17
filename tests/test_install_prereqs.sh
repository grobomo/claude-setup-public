#!/usr/bin/env bash
# Test scripts/install-prereqs.sh with no root, no sudo, no installs
# (#1028, #1039). Only --dry-run, --check and refusals are run; a fake
# sudo on PATH would fail the test if the script ever called it.
# --check runs against fakes: dnf (FAKE_DNF_RC), man (FAKE_MAN),
# rpm, gh, loginctl.
# rc is only read inside check strings (eval), so
# the linter sees it as unused (SC2034). The check strings and fake
# scripts are single-quoted on purpose: they expand later (SC2016).
# shellcheck disable=SC2034,SC2016
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/scripts/install-prereqs.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/bin"
printf '#!/bin/sh\necho SUDO-CALLED >>"%s/sudo.log"; exit 1\n' "$T" > "$T/bin/sudo"
printf '#!/bin/sh\n[ "$1 $2" = "-q check-update" ] && exit "${FAKE_DNF_RC:-0}"; exit 1\n' > "$T/bin/dnf"
printf '#!/bin/sh\n[ "${FAKE_MAN:-found}" = found ] && echo /x/sshd_config.5.gz && exit 0\necho "No manual entry for $2" >&2; exit 16\n' > "$T/bin/man"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/rpm"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/gh"
printf '#!/bin/sh\necho Linger=yes\n' > "$T/bin/loginctl"
chmod +x "$T/bin/"*
printf 'ID=almalinux\nVERSION_ID="10.3"\n' > "$T/el10"
printf 'ID=ubuntu\nVERSION_ID="24.04"\n' > "$T/ubuntu"
printf 'ID=almalinux\nVERSION_ID="9.4"\n' > "$T/el9"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
run() { PATH="$T/bin:$PATH" OS_RELEASE=$1 DNF_MAJOR=${DNF:-5} bash "$S" "${@:2}" 2>&1 </dev/null; }

out=$(run "$T/el10" --dry-run); rc=$?; out0=$out
check "1 dry-run exits 0" '[ $rc -eq 0 ]'
check "2 dry-run lists the dnf upgrade" 'grep -q "^DRY   sudo dnf upgrade -y" <<<"$out"'
check "3 dry-run uses dnf5 syntax" 'grep -q "addrepo --from-repofile=" <<<"$out"'
check "4 gh install has no -y" 'grep -q "^DRY   sudo dnf install gh$" <<<"$out"'
check "5 gh fingerprints printed" 'grep -q 2C6106201985B60E6C7AC87323F3D4EA75716059 <<<"$out"'
check "6 uses the existing package module" 'grep -q "install-podman-and-man-pages.sh" <<<"$out"'
check "7 sudo never called" '[ ! -e "$T/sudo.log" ]'
out=$(DNF=4 run "$T/el10" --dry-run)
check "8 dnf4 syntax" 'grep -q -- "--add-repo https://" <<<"$out"'
out=$(run "$T/ubuntu" --dry-run); rc=$?
check "9 refuses non-EL" '[ $rc -eq 1 ] && grep -q "EL distro" <<<"$out"'
out=$(run "$T/el9" --dry-run); rc=$?
check "10 refuses EL 9" '[ $rc -eq 1 ] && grep -q "needs EL 10" <<<"$out"'
out=$(run "$T/el10"); rc=$?
check "11 real mode refuses without a terminal" '[ $rc -eq 1 ] && grep -q "needs a terminal" <<<"$out"'
out=$(run "$T/el10" --bogus); rc=$?
check "12 bad flag exits 2" '[ $rc -eq 2 ]'
out=$(run "$T/el10" --dry-run --check); rc=$?
check "13 two flags exit 2" '[ $rc -eq 2 ]'
check "14 sudo still never called" '[ ! -e "$T/sudo.log" ]'
check "15 dry-run runs the dev-tools module" 'grep -q "^DRY   sudo sh .*/install-dev-tools.sh$" <<<"$out0"'
out=$(run "$T/el10" --check); rc=$?
check "16 check all ok exits 0" '[ $rc -eq 0 ] && grep -q "failed 0" <<<"$out"'
check "17 check 1b none pending" 'grep -q "^PASS  1b no updates pending$" <<<"$out"'
check "18 check 3 man page found" 'grep -q "^PASS  3 man page sshd_config$" <<<"$out"'
check "19 check reports dev tools" 'grep -q "^PASS  pkg ShellCheck$" <<<"$out" && grep -q "^PASS  pkg gnupg2$" <<<"$out"'
out=$(FAKE_DNF_RC=100 run "$T/el10" --check); rc=$?
check "20 check 1b pending fails" '[ $rc -eq 1 ] && grep -q "^FAIL  1b .*(updates available)" <<<"$out"'
out=$(FAKE_DNF_RC=1 run "$T/el10" --check); rc=$?
check "21 check 1b dnf error fails" '[ $rc -eq 1 ] && grep -q "^FAIL  1b .*error 1)" <<<"$out"'
out=$(FAKE_MAN=missing run "$T/el10" --check); rc=$?
check "22 check 3 man missing fails" '[ $rc -eq 1 ] && grep -q "^FAIL  3 man page sshd_config$" <<<"$out"'
check "23 sudo never called in --check" '[ ! -e "$T/sudo.log" ]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
