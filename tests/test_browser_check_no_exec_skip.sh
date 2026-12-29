#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4094: when the exec preflight fails (#694), check-comms-app-browser
# must try the plain-file fallback (lesson 726), not exit 3. Fake
# podman (preflight fails) and fake unshare: no container, no browser.
# Usage: bash tests/test_browser_check_no_exec_skip.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S=${TOOL:-$D/tools/check-comms-app-browser}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
mkdir -p "$T/venv/lib/python3.12/site-packages/playwright"
# a fake image rootfs: tiny non-ELF files are enough for the copier
R=$T/rootfs; mkdir -p "$R/usr/lib64/chromium-browser"
echo x > "$R/usr/lib64/chromium-browser/headless_shell"
echo x > "$R/usr/lib64/libatomic.so.1"
cat > "$T/podman" <<SH
#!/bin/sh
case "\$1 \${2:-}" in
"image mount") echo "$R" ;;
"image umount") ;;
image*) exit 0 ;;
unshare*) shift; exec "\$@" ;;
run*) echo run >> "$T/podman-run.log"; exit 127 ;;
*) exit 0 ;;
esac
SH
# fake unshare: "-Urn true" is the probe; else log, act like a pass
cat > "$T/unshare" <<SH
#!/bin/sh
[ "\$2" = true ] && exit 0
echo "\$*" > "$T/unshare.log"
echo "40 screenshots, 0 page errors"; echo "0 failed check(s)"
SH
chmod +x "$T/podman" "$T/unshare"
printf 'MemAvailable: 1500000 kB\n' > "$T/mem"
export PODMAN=$T/podman UNSHARE=$T/unshare MEMINFO=$T/mem \
  PW_VENV=$T/venv LOADAVG=/dev/null CHECK_LOCK=$T/lock
fails=0
ok() { if [ "$2" = y ]; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
out=$("$S" 2>&1); rc=$?
echo "$out" | sed 's/^/  | /'
ok "1 failed preflight does not skip (rc $rc, want 0)" "$([ "$rc" = 0 ] && echo y)"
ok "2 says it falls back" "$(echo "$out" | grep -q '^fallback: node cannot exec' && echo y)"
ok "3 fallback ran in a user namespace" "$(grep -q -- '-Urn env' "$T/unshare.log" 2>/dev/null && echo y)"
ok "4 with --no-sandbox and the copied Chromium" "$(grep -q 'CHROME_ARGS=--no-sandbox' "$T/unshare.log" 2>/dev/null && grep -q 'bf/chrome/headless_shell' "$T/unshare.log" && echo y)"
ok "5 no container run after the preflight" "$([ "$(wc -l < "$T/podman-run.log")" = 1 ] && echo y)"
# no user namespace either: then (only then) skipped
printf '#!/bin/sh\nexit 1\n' > "$T/unshare"
out=$("$S" 2>&1); rc=$?
ok "6 no userns -> skipped rc 3 (rc $rc)" "$([ "$rc" = 3 ] && echo "$out" | grep -q 'no user namespace' && echo y)"
[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
