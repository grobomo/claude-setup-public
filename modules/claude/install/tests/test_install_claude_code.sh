#!/usr/bin/env bash
# Tests for install-claude-code.sh with stub tools on PATH (curl, gpg,
# rpm, dnf, apt-get, apk, claude) and a fake /etc under ROOT. No
# network, no root, no containers (dnf in containers needs too much RAM
# for the reference server: plan claude-code-package-install.md).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=$HERE/install-claude-code.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
B=$T/bin; mkdir -p "$B"; export LOG=$T/calls
GOOD=31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE
stub() { printf '#!/bin/sh\necho "%s $*" >> "$LOG"\n%s\n' "$1" "$2" > "$B/$1"; chmod +x "$B/$1"; }
# curl: -o FILE as the last two args; install.sh fixture marks it ran.
stub curl 'eval "out=\${$#}"; case "$*" in *install.sh*) printf "echo native-ran >> \"%s\"\n" "$LOG" > "$out" ;; *) echo key > "$out" ;; esac; [ "${CURL_FAIL:-}" != 1 ]'
stub gpg 'printf "pub:x\nfpr:::::::::%s:\n" "${KEY_FPR:-'$GOOD'}"'
stub rpm 'true'
stub dnf '[ "${PKG_FAIL:-}" != 1 ]'
stub apt-get '[ "${PKG_FAIL:-}" != 1 ]'
stub apk '[ "${PKG_FAIL:-}" != 1 ]'
stub claude 'echo "9.9.9 (Claude Code)"'
stub verify 'exit ${VERIFY_RC:-0}'
osr() { printf 'NAME=x\nID=%s\nID_LIKE="%s"\n' "$1" "$2" > "$T/os"; }
export PATH=$B:$PATH OS_RELEASE=$T/os ROOT=$T/root VERIFY_CMD=$B/verify ASSUME_ROOT=1
unset SUDO_USER  # hermetic: the host may run us under sudo (#769)
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
run() { rm -rf "$ROOT" "$LOG"; out=$(sh "$S" "$@" 2>&1); rc=$?; }

osr almalinux "rhel centos fedora"; run
check "1 AlmaLinux: dnf repo written, package installed, exit 0" '[ $rc -eq 0 ] && grep -q "^baseurl=https://downloads.claude.ai/claude-code/rpm/stable$" "$ROOT/etc/yum.repos.d/claude-code.repo" && grep -q "gpgcheck=1" "$ROOT/etc/yum.repos.d/claude-code.repo" && grep -q "^dnf -y install claude-code" "$LOG" && [[ "$out" == *"installed via dnf package (stable channel): 9.9.9"* ]]'
check "1b key imported only after the fingerprint check" '[ "$(grep -n "^gpg" "$LOG" | cut -d: -f1)" -lt "$(grep -n "^rpm --import" "$LOG" | cut -d: -f1)" ]'
osr ubuntu debian; run --channel latest
check "2 Ubuntu: apt line for the latest channel, signed-by key" 'grep -qx "deb \[signed-by=/etc/apt/keyrings/claude-code.asc\] https://downloads.claude.ai/claude-code/apt/latest latest main" "$ROOT/etc/apt/sources.list.d/claude-code.list" && [ -s "$ROOT/etc/apt/keyrings/claude-code.asc" ] && grep -q "^apt-get install -y claude-code" "$LOG"'
osr alpine ""; run; run2=$(sh "$S" 2>&1)
check "3 Alpine: repo line added once (rerun safe), apk add" '[ "$(grep -c "apk/stable" "$ROOT/etc/apk/repositories")" = 1 ] && grep -q "^apk add bash claude-code" "$LOG" && [[ "$out" == *"no published fingerprint"* ]]'
osr rocky "rhel centos fedora"; KEY_FPR=DEADBEEF run
check "4 wrong key fingerprint: STOP, exit 4, nothing installed, no fallback" '[ $rc -eq 4 ] && [[ "$out" == *"STOP"* ]] && ! grep -q "^dnf" "$LOG" && ! grep -q native-ran "$LOG" && [ ! -e "$ROOT/etc/yum.repos.d/claude-code.repo" ]'
PKG_FAIL=1 run
check "5 package install fails: native fallback, installer saved+hashed, verified" '[ $rc -eq 0 ] && grep -q native-ran "$LOG" && [[ "$out" == *"installer sha256 "*"(saved, not piped)"*"binary verified"*"installed via native installer"* ]]'
osr arch ""; run
check "6 unknown OS: straight to native" '[ $rc -eq 0 ] && [[ "$out" == *"OS not recognised"* ]] && grep -q native-ran "$LOG" && ! grep -q "^gpg" "$LOG"'
osr fedora ""; ASSUME_ROOT=0 run
check "7 not root: says so, native fallback (user install)" '[ $rc -eq 0 ] && [[ "$out" == *"needs root"* ]] && grep -q native-ran "$LOG" && ! grep -q "^dnf" "$LOG"'
run --native
check "8 --native skips the repo" '[[ "$out" == *"--native"* ]] && ! grep -q "^dnf" "$LOG" && grep -q native-ran "$LOG"'
PKG_FAIL=1 VERIFY_RC=1 run
check "9 fallback binary fails verification: exit 1" '[ $rc -eq 1 ] && [[ "$out" == *"NOT verified"*"FAILED"* ]]'
PKG_FAIL=1 VERIFY_RC=3 run
check "10 verify cannot reach network: installed, warned" '[ $rc -eq 0 ] && [[ "$out" == *"could not reach the manifest"* ]]'
PKG_FAIL=1 CURL_FAIL=1 run
check "11 nothing works: exit 1" '[ $rc -eq 1 ] && [[ "$out" == *"FAILED: no install method worked"* ]]'
run --channel beta
check "12 bad channel: usage, exit 2" '[ $rc -eq 2 ]'
stub runuser 'shift 3; "$@"'
# hermetic home: the runner user may have no ~/.local/bin, and
# readlink -f then prints nothing (CI failure of test 13, #769)
mkdir -p "$T/home/.local/bin"; : > "$T/home/.local/bin/claude"
stub getent 'echo "u:x:1:1::'"$T"'/home:/bin/sh"'
PKG_FAIL=1 SUDO_USER=$(id -un) run
check "13 fallback under sudo: installs as that user, verifies that user's binary" '[ $rc -eq 0 ] && grep -q "^runuser -u $(id -un) -- bash" "$LOG" && grep -q "^verify .*/.local/" "$LOG"'
# 14-18: native copy retired after a package install (#878), fake HOME
H=$T/h14
nh() { rm -rf "$H"; mkdir -p "$H/.local/bin"; echo bin > "$H/.local/bin/claude"; }
osr almalinux "rhel centos fedora"
nh; HOME=$H run
check "14 package install: native claude renamed, autoupdater off" '[ $rc -eq 0 ] && [ ! -e "$H/.local/bin/claude" ] && [ -e "$H/.local/bin/claude-native" ] && grep -q "\"DISABLE_AUTOUPDATER\": \"1\"" "$H/.claude/settings.json"'
nh; mkdir "$H/.claude"; echo '{"model":"x","env":{"A":"b","DISABLE_AUTOUPDATER":"0"}}' > "$H/.claude/settings.json"; HOME=$H run
check "15 existing DISABLE_AUTOUPDATER kept; other settings kept" 'grep -q "\"0\"" "$H/.claude/settings.json" && grep -q "\"model\"" "$H/.claude/settings.json" && [ -e "$H/.local/bin/claude-native" ]'
nh; HOME=$H run; cp "$H/.claude/settings.json" "$T/s1"; HOME=$H run
check "16 rerun is idempotent" '[ $rc -eq 0 ] && cmp -s "$T/s1" "$H/.claude/settings.json" && [ -e "$H/.local/bin/claude-native" ]'
nh; HOME=$H run --native
check "17 --native leaves the copy and settings alone" '[ -e "$H/.local/bin/claude" ] && [ ! -e "$H/.local/bin/claude-native" ] && [ ! -e "$H/.claude/settings.json" ]'
nh; mkdir "$H/.claude"; echo 'not json' > "$H/.claude/settings.json"; HOME=$H run
check "18 bad settings.json untouched, warned, exit 0" '[ $rc -eq 0 ] && [ "$(cat "$H/.claude/settings.json")" = "not json" ] && [[ "$out" == *"not usable JSON"* ]]'
# 19-21: the user's files are touched as the user, never as root (#878 review)
V=$T/victim
nh; mkdir "$H/.claude"; echo '{"v":1}' > "$V"; chmod 640 "$V"; ln -s "$V" "$H/.claude/settings.json"
v0=$(stat -c %u:%a "$V"); HOME=$H run
check "19 settings.json symlink to a victim: victim and link untouched" '[ $rc -eq 0 ] && [ "$(cat "$V")" = "{\"v\":1}" ] && [ "$(stat -c %u:%a "$V")" = "$v0" ] && [ -L "$H/.claude/settings.json" ] && [[ "$out" == *"is a symlink"* ]]'
nh; mkdir "$H/.claude"; echo '{}' > "$H/.claude/settings.json"; echo precious > "$V"; ln -s "$V" "$H/.claude/settings.json.tmp"
HOME=$H run
check "20 planted settings.json.tmp symlink: victim untouched, settings written" '[ $rc -eq 0 ] && [ "$(cat "$V")" = precious ] && [ "$(stat -c %u:%a "$V")" = "$v0" ] && grep -q "\"DISABLE_AUTOUPDATER\": \"1\"" "$H/.claude/settings.json"'
rm -rf "${T:?}/home"; mkdir -p "$T/home/.local/bin"; : > "$T/home/.local/bin/claude"; SUDO_USER=$(id -un) run
check "21 under sudo the user step runs via runuser as that user, no chown" '[ $rc -eq 0 ] && grep -q "^runuser -u $(id -un) -- sh .*retire.sh" "$LOG" && ! grep -Eq "^[[:space:]]*chown " "$S" && [ -e "$T/home/.local/bin/claude-native" ]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
