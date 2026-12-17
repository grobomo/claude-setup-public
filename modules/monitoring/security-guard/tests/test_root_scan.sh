#!/bin/bash
# Tests for the root scan (#258 phase 3): claude-guard-root-scan.py on a
# fake root (--test-root, fake visudo/sudo/sshd/wg/ausearch), the guard
# reading its JSON, and install-root-scan.sh --dest. No root needed.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
R=$T/root
mkdir -p "$R/etc/sudoers.d" "$R/usr/local/sbin" "$R/bin" "$R/ctl"
printf 'root ALL=(ALL) ALL\n%%wheel ALL=(ALL) ALL\n' > "$R/etc/sudoers"
printf 'claude ALL=(root) /usr/local/sbin/claude-sudo-window\n' > "$R/etc/sudoers.d/claude"
chmod 440 "$R/etc/sudoers" "$R/etc/sudoers.d/claude"
printf '%s\n' 'root:x:0:0::/root:/bin/bash' 'bin:x:1:1::/bin:/sbin/nologin' \
  'claude:x:1001:1001::/home/claude:/bin/bash' 'svc:x:1002:1002::/:/sbin/nologin' > "$R/etc/passwd"
printf 'wheel:x:10:user1,claude\n' > "$R/etc/group"
echo 'echo hi' > "$R/usr/local/sbin/claude-sudo-window"
# fake tools: they find the fake root from their own path (the scan
# passes no env but PATH and LC_ALL)
cat > "$R/bin/visudo" <<'S'
#!/bin/sh
exit "$(cat "$(dirname "$0")/../ctl/visudo_rc" 2>/dev/null || echo 0)"
S
cat > "$R/bin/sudo" <<'S'
#!/bin/sh
# sudo -n -l -U USER: rules of USER from the fake sudoers files
E=$(dirname "$0")/../etc; U=$4
echo "Matching Defaults entries for $U on host:"
echo "    env_reset"
r=$(grep -h "^$U " "$E/sudoers" "$E"/sudoers.d/* 2>/dev/null | sed 's/^[^ ]* [^=]*=/    /')
if [ -n "$r" ]; then echo; echo "User $U may run the following commands on host:"; echo "$r"
else echo "User $U is not allowed to run sudo on host."; fi
S
printf '#!/bin/sh\necho "port 22"\necho "permitrootlogin no"\n' > "$R/bin/sshd"
printf '#!/bin/sh\nprintf "wg0\\tPUBKEYAAAA=\\n"\n' > "$R/bin/wg"
cat > "$R/bin/ausearch" <<'S'
#!/bin/sh
F=$(dirname "$0")/../ctl/audit.txt
[ -s "$F" ] || { echo "<no matches>" >&2; exit 1; }
cat "$F"; : > "$F"
S
chmod 755 "$R"/bin/*
SCAN="python3 -I $D/claude-guard-root-scan.py --test-root $R"
J=$R/var/lib/claude-guard/root-scan.json

# guard side: a manifest with only the root-scan entry
cat > "$T/m.json" <<M
{"entries": [{"name": "root-scan", "path": "$J", "filter": "rootscan", "show": true, "if_readable": true}]}
M
export GUARD_MANIFEST=$T/m.json GUARD_STATE=$T/st GUARD_SAY=/bin/false
G="python3 -I $D/check-security-drift.py"

out=$($G baseline --approved https://example.invalid/1 2>&1)
check "1 not installed at baseline: warning, not checked" 'grep -q "root-scan unreadable.*if_readable" <<<"$out"'
A=$(sed -n 's/^security-guard anchor: //p' <<<"$out")
out=$($G check --anchor "$A" 2>&1); rc=$?
check "2 still not installed: clean" '[ $rc -eq 0 ]'

out=$($SCAN 2>&1); rc=$?
check "3 scan exits 0 and writes the JSON" '[ $rc -eq 0 ] && [ -f "$J" ]'
check "4 JSON mode 644" '[ "$(stat -c %a "$J")" = 644 ]'
out=$(cat "$J")
check "5 JSON has sudoers hashes, visudo ok, users root+claude only" 'python3 -c "
import json,sys; d=json.load(open(sys.argv[1]))
assert d[\"visudo_ok\"] and len(d[\"sudoers\"])==2 and not d[\"errors\"], d
assert sorted(d[\"rights\"])==[\"claude\",\"root\"], d[\"rights\"]
assert d[\"rights\"][\"claude\"][\"nopasswd\"]==0 and d[\"rights\"][\"root\"][\"all\"]==1
assert d[\"wheel\"]==[\"claude\",\"user1\"] and d[\"wg_peers\"]==[\"PUBKEYAAAA=\"]
assert d[\"sshd_t_sha256\"] and \"claude-sudo-window\" in d[\"sbin\"]" "$J"'
check "6 no rule text in JSON (no ALL=, no NOPASSWD, no sbin path)" '! grep -qE "ALL=|NOPASSWD|/usr/local/sbin/claude|env_reset" "$J"'
check "7 root scan never reads environment variables" '! grep -qE "os\.environ|getenv" "$D/claude-guard-root-scan.py"'

out=$($G check --anchor "$A" 2>&1); rc=$?
check "8 installed after baseline: drift (if_readable)" '[ $rc -eq 1 ] && grep -q "^drift root-scan" <<<"$out"'
out=$($G baseline --approved https://example.invalid/2 2>&1)
A=$(sed -n 's/^security-guard anchor: //p' <<<"$out")
$SCAN; out=$($G check --anchor "$A" 2>&1); rc=$?
check "9 new baseline, rescan, nothing changed: clean" '[ $rc -eq 0 ] && grep -q "security-guard: clean" <<<"$out"'

printf 'claude ALL=(ALL) NOPASSWD: ALL\n' > "$R/etc/sudoers.d/zz-planted"; chmod 440 "$R/etc/sudoers.d/zz-planted"
$SCAN; out=$($G check --anchor "$A" 2>&1); rc=$?
check "10 planted NOPASSWD line: drift, shows nopasswd claude:1" '[ $rc -eq 1 ] && grep -q "^drift root-scan.*now: nopasswd claude:1,root:0" <<<"$out"'
check "11 planted rule text not in JSON or findings" '! grep -q "ALL=" "$J" "$T/st/findings.jsonl"'
rm "$R/etc/sudoers.d/zz-planted"

touch "$R/etc/sudoers.d/wide"; chmod 666 "$R/etc/sudoers.d/wide"
$SCAN; out=$($G check --anchor "$A" 2>&1); rc=$?
check "12 mode 666 sudoers.d file: finding" '[ $rc -eq 1 ] && grep -q "^root-scan root-scan: /etc/sudoers.d/wide mode 666.*group/other writable" <<<"$out"'
B=$($G baseline --approved https://example.invalid/3 2>&1 | sed -n 's/^security-guard anchor: //p')
out=$($G check --anchor "$B" 2>&1); rc=$?
check "12b bad mode already in the baseline: still a finding" '[ $rc -eq 1 ] && grep -q "/etc/sudoers.d/wide mode 666" <<<"$out" && ! grep -q "^drift" <<<"$out"'
rm "$R/etc/sudoers.d/wide"; $SCAN
A=$($G baseline --approved https://example.invalid/2 2>&1 | sed -n 's/^security-guard anchor: //p')

echo 1 > "$R/ctl/visudo_rc"
$SCAN; out=$($G check --anchor "$A" 2>&1); rc=$?
check "13 visudo -c fails: finding" '[ $rc -eq 1 ] && grep -q "visudo -c failed" <<<"$out"'
rm "$R/ctl/visudo_rc"

$SCAN
python3 -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d["time"]-=7200;json.dump(d,open(p,"w"))' "$J"
out=$($G check --anchor "$A" 2>&1); rc=$?
check "14 stale JSON (2 h old): finding" '[ $rc -eq 1 ] && grep -q "^root-scan-stale root-scan: root-scan.json is 120 min old" <<<"$out"'
check "15 stale but same content: no drift finding" '! grep -q "^drift" <<<"$out"'

echo 'type=SYSCALL msg=audit(1.0:5) : arch=x86_64 syscall=openat success=yes auid=user1 uid=root exe=/usr/bin/touch key=claude-sudoers' > "$R/ctl/audit.txt"
echo 'type=PATH msg=audit(1.0:5) : item=0 name=/etc/sudoers.d/secret-rule-name' >> "$R/ctl/audit.txt"
$SCAN; out=$($G check --anchor "$A" 2>&1); rc=$?
check "16 audit hit: finding with auid and exe" '[ $rc -eq 1 ] && grep -q "^root-change root-scan: 1 audited change(s): user1 via /usr/bin/touch x1" <<<"$out"'
check "17 audit file names not in JSON" '! grep -q "secret-rule-name" "$J"'
$SCAN; out=$($G check --anchor "$A" 2>&1); rc=$?
check "18 next run: hits are since last run only, clean" '[ $rc -eq 0 ]'

mv "$R/bin/wg" "$R/wg.off"
$SCAN; out=$($G check --anchor "$A" 2>&1); rc=$?
check "19 a tool fails: scan error is a finding (no fail open)" '[ $rc -eq 1 ] && grep -q "scan errors: wg" <<<"$out"'
mv "$R/wg.off" "$R/bin/wg"

rm "$J"; out=$($G check --anchor "$A" 2>&1); rc=$?
check "20 JSON deleted after it was readable: unreadable finding" '[ $rc -eq 1 ] && grep -q "^unreadable root-scan" <<<"$out"'

# installer, into a temp dest (no systemctl, no root)
I=$T/inst
out=$(bash "$D/install-root-scan.sh" --dest "$I" 2>&1); rc=$?
check "21 installer --dest: files with the planned modes" '[ $rc -eq 0 ] && [ "$(stat -c %a "$I/usr/local/sbin/claude-guard-root-scan")" = 755 ] && [ "$(stat -c %a "$I/etc/systemd/system/claude-guard-root-scan.timer")" = 644 ] && [ "$(stat -c %a "$I/etc/audit/rules.d/claude-guard.rules")" = 640 ]'
check "22 installed script is byte-identical (pinned sha matches)" 'cmp -s "$D/claude-guard-root-scan.py" "$I/usr/local/sbin/claude-guard-root-scan"'
check "23 audit rules watch sudoers, sudoers.d, sbin, sshd_config" 'for w in /etc/sudoers /etc/sudoers.d/ /usr/local/sbin/ /etc/ssh/sshd_config; do grep -qxF -- "-w $w -p wa -k claude-sudoers" "$I/etc/audit/rules.d/claude-guard.rules" || exit 1; done'
check "24 timer runs every 15 min" 'grep -qx "OnCalendar=\*:0/15" "$I/etc/systemd/system/claude-guard-root-scan.timer"'
out=$(bash "$D/install-root-scan.sh" --dest "$I" --undo 2>&1); rc=$?
check "25 --undo removes every file" '[ $rc -eq 0 ] && [ -z "$(find "$I" -type f)" ]'
out=$(bash "$D/install-root-scan.sh" 2>&1); rc=$?
check "26 live install refuses without root" '[ $rc -eq 1 ] && grep -q "run as root" <<<"$out"'

# #789 review: test hooks are never honored as root
L="import importlib.util as u; s=u.spec_from_file_location('rs', '$D/claude-guard-root-scan.py'); m=u.module_from_spec(s); s.loader.exec_module(m)"
out=$(python3 -I -c "$L; print(m.refuse_test_root_as_root(0), m.refuse_test_root_as_root(1000))" 2>&1)
check "27 refuse_test_root_as_root: uid 0 refused, 1000 not" '[ "$out" = "True False" ]'
X=$T/asroot; mkdir -p "$X"
out=$(python3 -I -c "$L; import sys; sys.exit(m.main(['--test-root', '$X'], euid=0))" 2>&1); rc=$?
check "28 main --test-root as euid 0: exit 2, nothing written" '[ $rc -eq 2 ] && grep -q "refused as root" <<<"$out" && [ -z "$(ls -A "$X")" ]'
out=$(bash -c 'source "$1"; refuse_dest_as_root 0 && echo r0; refuse_dest_as_root 1000 || echo ok1000' _ "$D/install-root-scan.sh" 2>&1)
check "29 refuse_dest_as_root: uid 0 refused, 1000 not" '[ "$out" = "$(printf "r0\nok1000")" ]'
mkdir -p "$X/var/lib/claude-guard"
out=$(bash -c 'source "$1"; id() { echo 0; }; main --dest "$2" --undo' _ "$D/install-root-scan.sh" "$X" 2>&1); rc=$?
check "30 installer --dest with id -u 0: exit 2, nothing removed" '[ $rc -eq 2 ] && grep -q "refused as root" <<<"$out" && [ -d "$X/var/lib/claude-guard" ]'

# #789 review: a symlink in sbin is recorded, never followed, and alerts
echo 'secret target text' > "$T/target"
ln -s "$T/target" "$R/usr/local/sbin/evil-link"
$SCAN; out=$($G check --anchor "$A" 2>&1); rc=$?
check "31 sbin symlink: {link: true}, in sbin_bad, target not hashed" 'python3 -c "
import json,sys,hashlib; d=json.load(open(sys.argv[1]))
assert d[\"sbin\"][\"evil-link\"]=={\"link\": True}, d[\"sbin\"]
assert d[\"sbin_bad\"]==[\"evil-link: symlink\"], d[\"sbin_bad\"]
assert hashlib.sha256(open(sys.argv[2],\"rb\").read()).hexdigest() not in open(sys.argv[1]).read()" "$J" "$T/target"'
check "32 sbin symlink: guard finding" '[ $rc -eq 1 ] && grep -q "^root-scan root-scan: /usr/local/sbin/evil-link: symlink" <<<"$out"'
rm "$R/usr/local/sbin/evil-link"

# #1052: run from /usr/local/sbin the installer reads the fixed folder
out=$(bash -c 'source "$1"; src_dir /usr/local/sbin; src_dir /x/repo' _ "$D/install-root-scan.sh" 2>&1)
check "33 src_dir: sbin -> /usr/local/share/claude-guard, repo -> itself" '[ "$out" = "$(printf "/usr/local/share/claude-guard\n/x/repo")" ]'
out=$(FIXED=$T/evil bash -c 'source "$1"; src_dir /usr/local/sbin' _ "$D/install-root-scan.sh" 2>&1)
check "34 FIXED from the environment is ignored" '[ "$out" = /usr/local/share/claude-guard ]'
S=$T/share; mkdir -p "$S"
for f in claude-guard-root-scan.py claude-guard-root-scan.service claude-guard-root-scan.timer claude-guard.rules; do cp "$D/$f" "$S/"; done
echo '# fixed-dir copy' >> "$S/claude-guard-root-scan.py"
inst_fixed() { bash -c 'source "$1"; HERE=/usr/local/sbin; FIXED=$2; main --dest "$3"' _ "$D/install-root-scan.sh" "$1" "$2" 2>&1; }
I2=$T/inst2; out=$(inst_fixed "$S" "$I2"); rc=$?
check "35 from sbin: installs the fixed-folder files, not the repo ones" '[ $rc -eq 0 ] && cmp -s "$S/claude-guard-root-scan.py" "$I2/usr/local/sbin/claude-guard-root-scan" && [ -f "$I2/etc/audit/rules.d/claude-guard.rules" ]'
ln -sf "$T/target" "$S/claude-guard.rules"; I3=$T/inst3
out=$(inst_fixed "$S" "$I3"); rc=$?
check "36 symlinked source file: refused, nothing installed" '[ $rc -eq 1 ] && grep -q "claude-guard.rules is a symlink" <<<"$out" && [ ! -e "$I3" ]'
cp "$D/claude-guard.rules" --remove-destination "$S/"; ln -s "$S" "$T/share-link"
I5=$T/inst5
out=$(inst_fixed "$T/share-link" "$I5"); rc=$?
check "37 symlinked fixed folder: refused, nothing installed" '[ $rc -eq 1 ] && grep -q "share-link is a symlink" <<<"$out" && [ ! -e "$I5" ]'
I4=$T/inst4; rm "$S/claude-guard-root-scan.timer"
out=$(inst_fixed "$S" "$I4"); rc=$?
check "38 missing source file: refused" '[ $rc -eq 1 ] && grep -q "timer is a symlink or not a file" <<<"$out" && [ ! -e "$I4" ]'

echo "root scan: $pass passed, $fail failed"
[ "$fail" = 0 ]
