#!/usr/bin/env bash
# Tests for tools/scan-for-private-data.py on a throwaway tree.
# Planted values are joined at run time, so this file itself scans clean.
# Usage: bash tests/test_scan_for_private_data.sh
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S="python3 -I $HERE/tools/scan-for-private-data.py"
T=$(mktemp -d)
# Clean up even when interrupted (Lesson 28).
trap 'rm -rf "$T"' EXIT INT TERM
export HOME=$T/home   # never read the real ~/.config deny-list
unset PII_DENYLIST REQUIRE_DENYLIST
mkdir -p "$HOME" "$T/r/tools" "$T/r/docs"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
at='@'
reset() { rm -rf "$T/r/docs"; mkdir -p "$T/r/docs"; }

echo "plain text, ssh to USER${at}SERVER at 203.0.113.5" > "$T/r/docs/a.md"
out=$($S "$T/r" 2>&1); rc=$?
check "1 placeholders and documentation IPs: clean, exit 0" '[ $rc -eq 0 ] && [[ "$out" == *"0 finding(s)"* ]]'

reset; printf 'host is mybox-77 here\ncarbon-mybox-77x and xmybox-77\n' > "$T/r/docs/a.md"
out=$(PII_DENYLIST='mybox-77' $S "$T/r" 2>&1); rc=$?
check "2 deny-list: whole word found, value never printed" '[ $rc -eq 1 ] && [[ "$out" == *"docs/a.md:1: deny-list: entry 1"* ]] && [[ "$out" != *"mybox"* ]] && [ "$(echo "$out" | grep -c ": deny-list:")" = 1 ]'
out=$(PII_DENYLIST='MyBox-77' $S "$T/r" 2>&1)
check "3 deny-list: case-insensitive" '[[ "$out" == *"deny-list: entry 1"* ]]'

reset
k='-----BEGIN OPENSSH PRIVATE'; echo "$k KEY-----" > "$T/r/docs/k.txt"
echo "token gh""p_$(printf 'a%.0s' $(seq 36))" > "$T/r/docs/g.txt"
echo "key sk-""ant-$(printf 'b%.0s' $(seq 24))" > "$T/r/docs/c.txt"
echo "id AKIA""ABCDEFGHIJKLMNOP" > "$T/r/docs/w.txt"
out=$($S "$T/r" 2>&1); rc=$?
check "4 secrets: private key, GitHub, Anthropic, AWS found and masked" '[ $rc -eq 1 ] && [[ "$out" == *"private key"* && "$out" == *"GitHub token"* && "$out" == *"Anthropic key"* && "$out" == *"AWS key id"* ]] && [[ "$out" != *"aaaaaaaaaa"* ]]'

reset
printf 'mail jane.doe%sgmail.com\nok bob%sexample.com, noreply%santhropic.com, user%s1000.service, x%sallowed.test.com\n' "$at" "$at" "$at" "$at" "$at" > "$T/r/docs/e.md"
echo "x${at}allowed.test.com" > "$T/r/tools/scan-allowlist.txt"
out=$($S "$T/r" 2>&1); rc=$?
check "5 email: real one found; example, noreply, unit names, allow-list not" '[ $rc -eq 1 ] && [ "$(echo "$out" | grep -c ": email:")" = 1 ] && [[ "$out" == *"docs/e.md:1: email"* ]]'
rm -f "$T/r/tools/scan-allowlist.txt"

reset; printf 'public %s\nok 10.1.2.3 192.168.1.1 198.18.7.9 127.0.0.1 198.51.100.7\nversion 1.2.300.4 and 1.2.3.4.5\n' "8.8.""4.4" > "$T/r/docs/i.md"
out=$($S "$T/r" 2>&1); rc=$?
check "6 IPv4: public found; private, reserved, versions not" '[ $rc -eq 1 ] && [ "$(echo "$out" | grep -c ": IPv4:")" = 1 ] && [[ "$out" == *"docs/i.md:1: IPv4"* ]]'

reset; echo "clean" > "$T/r/docs/notes-mybox-77.md"
out=$(PII_DENYLIST='mybox-77' $S "$T/r" 2>&1); rc=$?
check "7 file names are scanned too" '[ $rc -eq 1 ] && [[ "$out" == *": path: deny-list"* ]]'

reset; printf '\x00\x01mybox-77\xff\xfe' > "$T/r/docs/bin.dat"
out=$(PII_DENYLIST='mybox-77' $S "$T/r" 2>&1); rc=$?
check "8 binary files skipped" '[ $rc -eq 0 ]'

out=$(REQUIRE_DENYLIST=1 $S "$T/r" 2>&1); rc=$?
check "9 CI without the deny-list secret: refuses, exit 2" '[ $rc -eq 2 ] && [[ "$out" == *"refusing"* ]]'
out=$(PII_DENYLIST='' REQUIRE_DENYLIST=1 $S "$T/r" 2>&1); rc=$?
check "10 empty secret counts as missing in CI" '[ $rc -eq 2 ]'

mkdir -p "$HOME/.config/claude-setup"; printf '# c\nmybox-77\n' > "$HOME/.config/claude-setup/pii-denylist.txt"
reset; echo "on mybox-77" > "$T/r/docs/a.md"
out=$($S "$T/r" 2>&1); rc=$?
check "11 local deny-list file used when env is unset" '[ $rc -eq 1 ] && [[ "$out" == *"deny-list entries: 1"* ]]'

reset; printf '    uses: mybox-77/repo/.github/workflows/w.yml@abc\n' > "$T/r/docs/a.yml"
out=$(PII_DENYLIST='mybox-77' $S "$T/r" 2>&1); rc=$?
check "12 owner in a uses: ref is not a deny-list hit" '[ $rc -eq 0 ]'
reset; printf 'uses: x/mybox-77/w.yml@1  # mybox-77\n' > "$T/r/docs/a.yml"
out=$(PII_DENYLIST='mybox-77' $S "$T/r" 2>&1); rc=$?
check "13 rest of a uses: line still checked" '[ $rc -eq 1 ]'

reset; echo "host is mybox-77" > "$T/r/docs/a.md"
out=$(PII_DENYLIST='mybox-77' $S "$T/r/docs/a.md" 2>&1); rc=$?
check "14 a file path is refused, not a silent pass" '[ $rc -eq 2 ] && [[ "$out" == *"not a directory"* ]]'

reset
printf 'ok a%svps2.example.com a%sx.test a%sh.example a%sx.invalid a%sh.localhost\n' "$at" "$at" "$at" "$at" "$at" > "$T/r/docs/e.md"
out=$($S "$T/r" 2>&1); rc=$?
check "15 email: reserved domains (RFC 2606) and subdomains pass" '[ $rc -eq 0 ]'
for bad in example.com.evil.io notexample.com gmail.com example.test.io; do
  reset; echo "x a${at}$bad" > "$T/r/docs/e.md"
  out=$($S "$T/r" 2>&1); rc=$?
  check "16 email: $bad still found" '[ $rc -eq 1 ] && [[ "$out" == *": email:"* ]]'
done

reset
g="github"".com"
echo "see $g/someowner/somerepo/issues/167 here" > "$T/r/docs/u.md"
out=$($S "$T/r" 2>&1); rc=$?
check "17 full issue URL fails, says use #N, no deny-list needed" '[ $rc -eq 1 ] && [[ "$out" == *"docs/u.md:1: full issue URL: use #N, not a full issue URL"* ]] && [[ "$out" != *"someowner"* ]]'
echo "see $g/someowner/somerepo/pull/9 here" > "$T/r/docs/u.md"
out=$($S "$T/r" 2>&1); rc=$?
check "18 full PR URL fails too" '[ $rc -eq 1 ]'
printf 'see #167 and %s/USER/repo/issues/5 and %s/OWNER/r/pull/1\nrepo page %s/someowner/somerepo\n' "$g" "$g" "$g" > "$T/r/docs/u.md"
out=$($S "$T/r" 2>&1); rc=$?
check "19 #N, placeholder owners and repo links pass" '[ $rc -eq 0 ]'
echo "see $g/someowner/somerepo/issues/167" > "$T/r/docs/u.md"
echo "$g/someowner/somerepo/issues/167" > "$T/r/tools/scan-allowlist.txt"
out=$($S "$T/r" 2>&1); rc=$?
check "20 allow-listed third-party URL passes" '[ $rc -eq 0 ]'
rm -f "$T/r/tools/scan-allowlist.txt"
reset; echo "$g/someowner/somerepo/issues/167" > "$T/r/tools/x.sh"
out=$($S "$T/r" 2>&1); rc=$?
check "21 code files are not checked" '[ $rc -eq 0 ]'

echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
