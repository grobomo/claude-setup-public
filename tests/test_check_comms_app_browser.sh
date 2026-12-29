#!/bin/bash
# Tests for tools/check-comms-app-browser (#670): fake podman, no
# container. Usage: bash tests/test_check_comms_app_browser.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S=${TOOL:-$D/tools/check-comms-app-browser}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
mkdir -p "$T/venv/lib/python3.12/site-packages/playwright"
# fake podman: image exists unless $T/noimage; load makes it exist;
# run saves args and the /src listing, then acts by $T/mode.
cat > "$T/podman" <<SH
#!/bin/sh
case "\$1" in
rm) echo "\$*" >> "$T/rm.log" ;;
image) [ ! -e "$T/noimage" ] ;;
load) rm -f "$T/noimage"; echo loaded > "$T/loaded" ;;
run) case "\$*" in *"node --version") [ -e "$T/nonode" ] && exit 127; echo v22; exit 0 ;; esac
  printf '%s\n' "\$@" > "$T/args"
  for a in "\$@"; do case "\$a" in *:/src:*) s=\${a%%:/src:*}; ls -A "\$s" > "$T/src.ls"
    [ -e "\$s/WIP.txt" ] && echo wip > "$T/wip" ;; esac; done
  for a in "\$@"; do case "\$a" in *:/out:*) o=\${a%%:/out:*}; echo png > "\$o/shot-1.png" ;; esac; done
  case "\$*" in *SHOTS_PY=/src/*) echo "script output line"; echo '{}' > "\$o/list.json"; ln -s /etc/passwd "\$o/evil" ;; esac
  case \$(cat "$T/mode" 2>/dev/null) in
  hang) echo \$\$ > "$T/hang.pid"; exec sleep 30 ;;
  fail) echo "FAIL #574 fixture timed out"; echo "2 screenshots, 0 page errors"
        echo "1 failed check(s)"; echo "  #574 fixture timed out"; exit 1 ;;
  crash) echo "boom: no chrome"; exit 126 ;;
  pycrash) echo "0 failed check(s)"; echo "Exception: Connection closed"; exit 1 ;;
  nodelib) echo "node: error while loading shared libraries: libatomic.so.1"; exit 127 ;;
  *) echo "40 screenshots, 0 page errors"; echo "0 failed check(s)" ;;
  esac ;;
*) exit 9 ;;
esac
SH
chmod +x "$T/podman"
# fake python (#697): "py -m venv DIR" makes DIR/bin/pip, which
# "installs" playwright, or fails when $T/pipfail exists. Offline.
cat > "$T/py" <<SH
#!/bin/sh
d=\$3; mkdir -p "\$d/bin"
cat > "\$d/bin/pip" <<P
#!/bin/sh
[ -e "$T/pipfail" ] && { echo "pip: no network" >&2; exit 1; }
mkdir -p "\$d/lib/python3.12/site-packages/playwright"; echo y > "$T/pipped"
P
chmod +x "\$d/bin/pip"
SH
chmod +x "$T/py"
printf 'MemAvailable: 1500000 kB\n' > "$T/mem"
export PODMAN=$T/podman MEMINFO=$T/mem PW_VENV=$T/venv BROWSER_TAR=$T/img.tar
export PIP_PYTHON=$T/py CHECK_LOCK=$T/setup.lock
printf "0.10 0.1 0.1 1/200 9\n" > "$T/load0"; export LOADAVG=$T/load0 NPROC=64  # #951: not busy unless a test says so
fails=0
t() { n=$1 want_rc=$2 want=$3; shift 3
  out=$("$S" "$@" 2>&1); rc=$?
  if [ "$rc" = "$want_rc" ] && printf %s "$out" | grep -q -- "$want"; then echo "ok   $n"
  else echo "FAIL $n (rc=$rc): $out"; fails=$((fails+1)); fi; }
ok() { if [ "$2" ]; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }
touch "$D/WIP.txt"; trap 'rm -rf "$T" "$D/WIP.txt"' EXIT INT TERM
t "1 pass -> rc 0" 0 "comms-app browser check: passed"
for f in --network=none --cap-drop=all --security-opt=no-new-privileges --rm; do
  ok "1b run has $f" "$(grep -x -- "$f" "$T/args")"; done
ok "1c worktree mounted read-only" "$(grep -x '.*:/src:ro,Z' "$T/args")"
ok "1d playwright mounted read-only" "$(grep -x '.*/site-packages:/pw:ro,Z' "$T/args")"
ok "1h runs as the caller, owner of /out (#864)" "$(grep -A1 -x -- --user "$T/args" | grep -x "$(id -u):$(id -g)")"
ok "1e same script as CI" "$(grep -x /src/modules/comms-app/tests/take-screenshots.sh "$T/args")"
ok "1f copy has uncommitted file" "$([ -e "$T/wip" ] && echo y)"
ok "1g copy has no .git" "$(grep -qx .git "$T/src.ls" || echo y)"
# 1h-1k (#863): bounded and named; a killed caller removes it
ok "1h run has --timeout 300" "$(grep -x -A1 -- --timeout "$T/args" | grep -x 300)"
ok "1i run has a --name" "$(grep -x -A1 -- --name "$T/args" | grep -x 'claude-browser-check-.*')"
ok "1j finished run: rm -f also called" "$(grep -q '^rm -f claude-browser-check-' "$T/rm.log" && echo y)"
echo hang > "$T/mode"; rm -f "$T/rm.log" "$T/hang.pid"
CHECK_TIMEOUT=77 "$S" >/dev/null 2>&1 & sp=$!
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do [ -e "$T/hang.pid" ] && break; sleep 0.2; done
ok "1k CHECK_TIMEOUT passed" "$(grep -x 77 "$T/args")"
kill -TERM "$sp"; wait "$sp" 2>/dev/null; rc=$?
ok "1l killed caller exits 143" "$([ "$rc" = 143 ] && echo y)"
nm=$(grep -x 'claude-browser-check-.*' "$T/args")
ok "1m killed caller: rm -f NAME called" "$(grep -qx "rm -f $nm" "$T/rm.log" && echo y)"
kill "$(cat "$T/hang.pid")" 2>/dev/null
echo fail > "$T/mode"
# 1n-1u (#974): --keep DIR
rm -f "$T/mode"
t "1n no --keep: passes, prints no kept line" 0 "passed"
ok "1n2 no --keep: no kept line, nothing left" "$(printf %s "$out" | grep -q '^kept' || echo y)"
t "1o --keep copies the png, creates DIR" 0 "kept 1 screenshots in $T/kept/a" --keep "$T/kept/a/"
ok "1p png is in DIR" "$([ "$(cat "$T/kept/a/shot-1.png")" = png ] && echo y)"
t "1q --keep non-empty DIR -> refused rc 2" 2 "not an empty directory" --keep "$T/kept/a"
mkdir "$T/kept/e"; ln -s "$T/kept/e" "$T/kept/link"
t "1r --keep symlink -> refused rc 2" 2 "is a symlink" --keep "$T/kept/link"
t "1r2 --keep symlink with slash -> refused" 2 "is a symlink" --keep "$T/kept/link/"
ok "1r3 symlink target stayed empty" "$([ -z "$(ls -A "$T/kept/e")" ] && echo y)"
t "1s --keep without DIR -> usage rc 2" 2 "usage:" --keep
echo fail > "$T/mode"
t "1t --keep on a failing run still copies, rc 1" 1 "kept 1 screenshots in $T/kept/f" --keep "$T/kept/f"
ok "1u failed run: png kept" "$([ -f "$T/kept/f/shot-1.png" ] && echo y)"
echo fail > "$T/mode"
t "2 FAIL line shown, rc 1" 1 "^FAIL #574 fixture timed out"
echo crash > "$T/mode"
t "3 container error -> rc 2 with log" 2 "boom: no chrome"
echo pycrash > "$T/mode"
t "3b driver crash after a '0 failed' line, rc 1 -> exit 2, not 1" 2 "Exception: Connection closed"
echo nodelib > "$T/mode"
t "3c driver cannot load a library (rc 127) -> exit 2" 2 "libatomic.so.1"
rm "$T/mode"
touch "$T/nonode"; rm -f "$T/args"
# #4094: the skip is left only for a host with no user namespace;
# the fallback itself: tests/test_browser_check_no_exec_skip.sh
export UNSHARE=/bin/false
t "3d node cannot exec, no userns -> skipped rc 3" 3 "skipped: node cannot exec"
ok "3e skipped before the real run" "$([ ! -e "$T/args" ] && echo y)"
unset UNSHARE
rm "$T/nonode"
printf 'MemAvailable: 500000 kB\n' > "$T/mem"
t "4 low RAM -> skipped rc 3, no run" 3 "skipped: MemAvailable 488 MB < 800"
printf 'MemAvailable: 1500000 kB\n' > "$T/mem"
rm -f "$T/args"; CHECK_MIN_MB=9999 "$S" >/dev/null 2>&1
ok "4b skipped means podman run not called" "$([ ! -e "$T/args" ] && echo y)"
ok "4c all present: no setup lock taken" "$([ ! -e "$T/setup.lock" ] && echo y)"
# 5-7: auto-setup (#697) and --setup
touch "$T/noimage"; rm -f "$T/args"
t "5 no image, no tar -> skipped rc 3" 3 "setup: no image and no $T/img.tar"
ok "5a no tar: podman run not called" "$([ ! -e "$T/args" ] && echo y)"
echo data > "$T/img.tar"; chmod 644 "$T/img.tar"; chmod 755 "$T"
BROWSER_TAR_OWNER=$(id -un); export BROWSER_TAR_OWNER
GOOD=$(sha256sum "$T/img.tar" | cut -d' ' -f1)
export BROWSER_TAR_SHA256=0000000000000000000000000000000000000000000000000000000000000000
t "5b wrong pinned hash -> refused rc 2" 2 "setup: tar checksum mismatch" --setup
t "5c wrong hash, auto-setup -> rc 2" 2 "setup: tar checksum mismatch"
ok "5d wrong hash: podman load not called" "$([ ! -e "$T/loaded" ] && echo y)"
(unset BROWSER_TAR_SHA256; t "5e no pinned hash -> refused rc 2" 2 "BROWSER_TAR_SHA256 not set" --setup)
(unset BROWSER_TAR_OWNER; t "5f no owner -> refused rc 2" 2 "BROWSER_TAR_OWNER not set" --setup)
BROWSER_TAR_OWNER=nobody-else t "5g tar owned by someone else -> rc 2" 2 "not owned by nobody-else" --setup
chmod 664 "$T/img.tar"
BROWSER_TAR_SHA256=$GOOD t "5h group-writable tar -> rc 2" 2 "img.tar is group/world-writable" --setup
chmod 644 "$T/img.tar"; chmod 775 "$T"
BROWSER_TAR_SHA256=$GOOD t "5i group-writable dir -> rc 2" 2 "group/world-writable" --setup
chmod 755 "$T"
ok "5j refusals: podman load never called" "$([ ! -e "$T/loaded" ] && echo y)"
export BROWSER_TAR_SHA256=$GOOD
t "6 auto-setup loads image, then checks" 0 "^setup: loaded image$"
ok "6b correct hash: loaded" "$([ -e "$T/loaded" ] && echo y)"
ok "6c then the check ran" "$(printf %s "$out" | grep -x 'comms-app browser check: passed')"
touch "$T/noimage"; rm -f "$T/loaded"
t "6d --setup loads image from tar" 0 "setup ok" --setup
ok "6e --setup: loaded" "$([ -e "$T/loaded" ] && echo y)"
mv "$T/venv" "$T/v2"; touch "$T/pipfail"
t "7 no playwright, pip fails -> skipped rc 3" 3 "setup: pip install failed"
rm "$T/pipfail"; rm -rf "$T/venv"; touch "$T/noimage"
t "7b both missing -> one setup line, check runs" 0 "^setup: loaded image, installed playwright$"
ok "7c playwright from the new venv mounted" "$(grep -x "$T/venv/lib/python3.12/site-packages:/pw:ro,Z" "$T/args")"
rm -rf "$T/venv"; rm -f "$T/pipped"
flock "$T/setup.lock" sleep 5 & sleep 0.3
CHECK_LOCK_WAIT=1 t "7d lock held -> skipped rc 3" 3 "skipped: setup lock"
ok "7e lock held: no pip install" "$([ ! -e "$T/pipped" ] && echo y)"
wait
mv "$T/v2" "$T/venv"
t "8 bad arg -> rc 2" 2 "usage" --nope
# 8: pin file instead of env vars (#715)
unset BROWSER_TAR_OWNER BROWSER_TAR_SHA256
BROWSER_TAR_ENV_UID=$(id -u)
export BROWSER_TAR_ENV=$T/pin.env BROWSER_TAR_ENV_UID
rm -f "$T/loaded"; touch "$T/noimage"
printf 'BROWSER_TAR_OWNER=%s\nBROWSER_TAR_SHA256=%s\n' "$(id -un)" "$GOOD" > "$T/pin.env"; chmod 644 "$T/pin.env"
t "8 pin file, no env vars -> loads image" 0 "^setup: loaded image$"
chmod 666 "$T/pin.env"; rm -f "$T/loaded"; touch "$T/noimage"
t "8b writable pin file -> rc 2" 2 "not root-owned or writable"
chmod 644 "$T/pin.env"
BROWSER_TAR_ENV_UID=0 t "8c pin file owned by someone else -> rc 2" 2 "not root-owned"
ok "8d refusals: podman load never called" "$([ ! -e "$T/loaded" ] && echo y)"
sed -i 's/^BROWSER_TAR_SHA256=.*/BROWSER_TAR_SHA256=0000/' "$T/pin.env"
t "8e wrong hash in pin file -> rc 2" 2 "setup: tar checksum mismatch"
rm "$T/pin.env"
t "8f no pin file, no vars -> rc 2" 2 "BROWSER_TAR_OWNER not set"
unset BROWSER_TAR_ENV BROWSER_TAR_ENV_UID
# 8g: write-browser-tar-env prints the file
W=$D/tools/write-browser-tar-env
want=$(printf 'BROWSER_TAR_OWNER=%s\nBROWSER_TAR_SHA256=%s' "$(id -un)" "$GOOD")
ok "8g writer output" "$([ "$("$W" "$T/img.tar")" = "$want" ] && echo y)"
chmod 664 "$T/img.tar"
ok "8h writer refuses writable tar" "$("$W" "$T/img.tar" >/dev/null 2>&1 || echo y)"
chmod 644 "$T/img.tar"
grep -q 'PW_CDP_URL' "$D/modules/comms-app/tests/take-screenshots.py" && echo "ok   9 CDP hook in take-screenshots.py" || { echo "FAIL 9"; fails=$((fails+1)); }
grep -q 'install .*libatomic' "$D/modules/browsing/Containerfile" && echo "ok   10 Containerfile installs libatomic (Playwright node driver)" || { echo "FAIL 10 no libatomic in Containerfile"; fails=$((fails+1)); }
# 11: the real image (only where podman and the image exist; needs a rebuild after #670)
if command -v podman >/dev/null 2>&1 && podman image exists localhost/claude-browser 2>/dev/null; then
  site=$(ls -d "${HOME}"/.cache/claude-setup/pw-venv/lib/python3*/site-packages 2>/dev/null | head -n 1)
  if [ -n "$site" ] && [ -x "$site/playwright/driver/node" ]; then
    podman run --rm --network=none -v "$site":/pw:ro,Z localhost/claude-browser /pw/playwright/driver/node --version >/dev/null 2>&1 \
      && echo "ok   11 node driver runs in the image" || if podman run --rm --network=none -v "$site":/pw:ro,Z localhost/claude-browser /lib64/ld-linux-x86-64.so.2 /pw/playwright/driver/node --version >/dev/null 2>&1; then
        echo "skip 11 node runs only via ld.so: kernel exec refused in this account (#694)"; else { echo "FAIL 11 node driver does not run in the image (rebuild it: libatomic)"; fails=$((fails+1)); }; fi
  fi
fi
# 12 (#951): busy-server thresholds with fake /proc values
rm -f "$T/noimage"
printf '1.50 1.0 1.0 1/200 9\n' > "$T/load"; export NPROC=2 LOADAVG=$T/load
unset CHECK_TIMEOUT SHOT_TIMEOUT_MS
t "12 load 1.5 <= 2 CPUs: not busy" 0 "comms-app browser check: passed"
ok "12a not busy: no busy line" "$(printf %s "$out" | grep -qi '^busy server' || echo y)"
ok "12b not busy: SHOT_TIMEOUT_MS 30000" "$(grep -x 'SHOT_TIMEOUT_MS=30000' "$T/args")"
printf '2.01 1.0 1.0 1/200 9\n' > "$T/load"
LOADAVG=$T/load t "12c load 2.01 > 2 CPUs: busy line" 0 "^busy server (loadavg 2.01 > 2 CPUs): waits 90000 ms, container life 600 s"
ok "12d busy: SHOT_TIMEOUT_MS 90000" "$(grep -x 'SHOT_TIMEOUT_MS=90000' "$T/args")"
ok "12e busy: container life 600" "$(grep -x -A1 -- --timeout "$T/args" | grep -x 600)"
printf '2.00 1.0 1.0 1/200 9\n' > "$T/load"
LOADAVG=$T/load t "12f load == CPUs: not busy" 0 "comms-app browser check: passed"
ok "12g equal: no busy line" "$(printf %s "$out" | grep -qi '^busy server' || echo y)"
printf '0.10 1.0 1.0 1/200 9\n' > "$T/load"
printf 'MemAvailable: 716800 kB\n' > "$T/mem"
LOADAVG=$T/load CHECK_MIN_MB=100 t "12h MemAvailable 700 MB == limit: not busy" 0 "comms-app browser check: passed"
ok "12i equal mem: no busy line" "$(printf %s "$out" | grep -qi '^busy server' || echo y)"
printf 'MemAvailable: 716799 kB\n' > "$T/mem"
LOADAVG=$T/load CHECK_MIN_MB=100 t "12j MemAvailable 699 MB < 700: busy" 0 "^busy server (MemAvailable 699 MB < 700 MB)"
printf 'MemAvailable: 1500000 kB\n' > "$T/mem"
LOADAVG=$T/load SHOT_TIMEOUT_MS=45000 t "12k caller's SHOT_TIMEOUT_MS kept" 0 "passed"
ok "12l kept 45000 (not busy)" "$(grep -x 'SHOT_TIMEOUT_MS=45000' "$T/args")"
# 13: empty log, rc 255 -> a reason, not silence
cat > "$T/pod255" <<SH
#!/bin/sh
case "\$1" in image) exit 0 ;; rm) exit 0 ;; ps) echo claude-browser-check-1 ;;
run) case "\$*" in *"node --version") exit 0 ;; esac; exit 255 ;; esac
SH
chmod +x "$T/pod255"
PODMAN=$T/pod255 LOADAVG=$T/load t "13 rc 255, empty log -> reason + rc 2" 2 "no output from the container (rc 255)"
ok "13b names leftover containers" "$(printf %s "$out" | grep -q 'Leftover containers: claude-browser-check-1' && echo y)"
# 15 (#1044): --run SCRIPT DIR
LOADAVG=$T/load0; rm -f "$T/mode"
R=modules/claude/role-agents/ux-walker/facts.py
t "15 --run: whole script output shown, rc 0" 0 "^script output line" --run "$R" "$T/run/a"
ok "15b --run passes SHOTS_PY=/src/SCRIPT" "$(grep -x "SHOTS_PY=/src/$R" "$T/args")"
ok "15c --run passes SHOTS_ONLY=1" "$(grep -x 'SHOTS_ONLY=1' "$T/args")"
ok "15d --run keeps json and png" "$([ -f "$T/run/a/list.json" ] && [ -f "$T/run/a/shot-1.png" ] && echo y)"
ok "15e --run: kept line counts 2 files" "$(printf %s "$out" | grep -x "kept 2 files in $T/run/a")"
ok "15f --run: symlink in /out not copied" "$([ ! -e "$T/run/a/evil" ] && [ ! -L "$T/run/a/evil" ] && echo y)"
"$S" >/dev/null 2>&1
ok "15g no --run: SHOTS_PY and SHOTS_ONLY empty" "$(grep -qx 'SHOTS_PY=' "$T/args" && grep -qx 'SHOTS_ONLY=' "$T/args" && echo y)"
rm -f "$T/args"
t "15h --run absolute path -> refused rc 2" 2 "must be a path inside the repo" --run /etc/passwd "$T/run/b"
t "15i --run with .. -> refused rc 2" 2 "must be a path inside the repo" --run tools/../../x "$T/run/b"
t "15j --run missing file -> rc 2" 2 "no file nope.py" --run nope.py "$T/run/b"
t "15k --run without DIR -> usage rc 2" 2 "usage:" --run "$R"
t "15l --run non-empty DIR -> refused rc 2" 2 "not an empty directory" --run "$R" "$T/run/a"
ok "15m refusals: podman run not called" "$([ ! -e "$T/args" ] && echo y)"
# 15n-15p (#1044): the container side of --run, with a fake Chrome and curl
mkdir -p "$T/bin"; printf '#!/bin/sh\nexit 0\n' > "$T/bin/curl"
printf '#!/bin/sh\nexec sleep 5\n' > "$T/bin/chrome"; chmod +x "$T/bin/curl" "$T/bin/chrome"
printf 'import os, sys\nprint("ran", sys.argv[1:], os.environ["PW_CDP_URL"])\n' > "$T/s.py"
o=$(PATH=$T/bin:$PATH CHROME=$T/bin/chrome SHOTS_PY=$T/s.py sh "$D/modules/comms-app/tests/run-in-browser-image.sh" http://u /o 2>&1)
ok "15n run-in-browser-image.sh runs SHOTS_PY with URL, OUT, CDP" "$(printf %s "$o" | grep -xF "ran ['http://u', '/o'] http://127.0.0.1:9222")"
ok "15o take-screenshots.sh stops after the script on SHOTS_ONLY" "$(grep -qx '\[ -n "\${SHOTS_ONLY:-}" \] && exit \$rc' "$D/modules/comms-app/tests/take-screenshots.sh" && echo y)"
ok "15p take-screenshots.sh runs the facts test (CI)" "$(grep -q 'ux-walker/tests/test_facts.py' "$D/modules/comms-app/tests/take-screenshots.sh" && echo y)"
grep -q 'timeout after' "$D/modules/comms-app/tests/take-screenshots.py" && echo "ok   14 screenshots print load on a timeout" || { echo "FAIL 14"; fails=$((fails+1)); }
[ "$fails" = 0 ] && echo "all ok" || { echo "$fails failed"; exit 1; }
