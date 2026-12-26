#!/bin/bash
# Tests tests/live/check-runner-run-cgroup.sh (#3295, card MK,
# part of #1728) with a fake systemd-run that prints canned lines.
set -u
S=$(cd "$(dirname "$0")" && pwd)/live/check-runner-run-cgroup.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/bin"
cat >"$T/bin/systemd-run" <<'F'
#!/bin/bash
printf '%s\n' "$FAKE_OUT"
F
chmod +x "$T/bin/systemd-run"
pass=0 fail=0
U=0::/system.slice/run-u7.service
chk() { # NAME WANT_RC WANT_TEXT FAKE_OUT [ARGS...]
    local n=$1 rc=$2 txt=$3 fo=$4; shift 4
    local o r
    o=$(FAKE_OUT=$fo CGROUP_CHECK_TEST=1 PATH="$T/bin:$PATH" \
        bash "$S" "${@:-root}" 2>&1); r=$?
    if [ "$r" = "$rc" ] && [[ $o == *"$txt"* ]]; then
        pass=$((pass + 1))
    else
        fail=$((fail + 1)); echo "FAIL $n: rc=$r out=$o"
    fi
}
W=(root claude3)
chk same 0 ok: "unit-cg:$U"$'\n'"run-cg:$U" "${W[@]}"
chk under 0 ok: "unit-cg:$U"$'\n'"run-cg:$U/sub" "${W[@]}"
chk scope 1 FAIL: "unit-cg:$U"$'\n'"run-cg:0::/user.slice/user-1003.slice/session-c5.scope" "${W[@]}"
chk prefix 1 FAIL: "unit-cg:$U"$'\n'"run-cg:${U}x" "${W[@]}"
chk empty 2 inconclusive "unit-cg:$U"$'\n'"run-cg:" "${W[@]}"
chk sudo 2 inconclusive "unit-cg:$U"$'\n'"run-cg:sudo: a password is required" "${W[@]}"
chk usage 2 usage "" root
# dry run prints the command with User= and MemoryMax=1G
o=$(CGROUP_CHECK_TEST=1 PATH="$T/bin:$PATH" bash "$S" root claude3 --dry-run)
if [[ $o == systemd-run* && $o == *User=root* && $o == *MemoryMax=1G* ]]; then
    pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL dry: $o"; fi
# not root and no flag -> needs root (skip when the tester is root)
if [ "$(id -u)" != 0 ]; then
    o=$(PATH="$T/bin:$PATH" bash "$S" root claude3 2>&1); r=$?
    if [ $r = 2 ] && [[ $o == *"needs root"* ]]; then
        pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL root: $r $o"; fi
fi
echo "pass=$pass fail=$fail"
[ $fail = 0 ]
