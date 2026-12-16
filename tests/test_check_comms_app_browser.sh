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
image) [ ! -e "$T/noimage" ] ;;
load) rm -f "$T/noimage"; echo loaded > "$T/loaded" ;;
run) case "\$*" in *"node --version") [ -e "$T/nonode" ] && exit 127; echo v22; exit 0 ;; esac
  printf '%s\n' "\$@" > "$T/args"
  for a in "\$@"; do case "\$a" in *:/src:*) s=\${a%%:/src:*}; ls -A "\$s" > "$T/src.ls"
    [ -e "\$s/WIP.txt" ] && echo wip > "$T/wip" ;; esac; done
  case \$(cat "$T/mode" 2>/dev/null) in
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
printf 'MemAvailable: 1500000 kB\n' > "$T/mem"
export PODMAN=$T/podman MEMINFO=$T/mem PW_VENV=$T/venv BROWSER_TAR=$T/img.tar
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
ok "1e same script as CI" "$(grep -x /src/modules/comms-app/tests/take-screenshots.sh "$T/args")"
ok "1f copy has uncommitted file" "$([ -e "$T/wip" ] && echo y)"
ok "1g copy has no .git" "$(grep -qx .git "$T/src.ls" || echo y)"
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
t "3d node cannot exec in image -> skipped rc 3" 3 "skipped: node cannot exec"
ok "3e skipped before the real run" "$([ ! -e "$T/args" ] && echo y)"
rm "$T/nonode"
printf 'MemAvailable: 500000 kB\n' > "$T/mem"
t "4 low RAM -> skipped rc 3, no run" 3 "skipped: MemAvailable 488 MB < 800"
printf 'MemAvailable: 1500000 kB\n' > "$T/mem"
rm -f "$T/args"; CHECK_MIN_MB=9999 "$S" >/dev/null 2>&1
ok "4b skipped means podman run not called" "$([ ! -e "$T/args" ] && echo y)"
touch "$T/noimage" "$T/img.tar"
t "5 no image -> skipped rc 3" 3 "skipped: no image"
echo data > "$T/img.tar"; echo "0000000000000000000000000000000000000000000000000000000000000000  img.tar" > "$T/img.tar.sha256"
t "5b wrong checksum -> refused rc 2" 2 "setup: tar checksum mismatch" --setup
ok "5c wrong checksum: podman load not called" "$([ ! -e "$T/loaded" ] && echo y)"
(cd "$T" && sha256sum img.tar > img.tar.sha256)
t "6 setup loads image from tar" 0 "setup ok" --setup
ok "6b correct checksum: loaded" "$([ -e "$T/loaded" ] && echo y)"
rm -f "$T/noimage"; mv "$T/venv" "$T/v2"
t "7 no playwright -> skipped rc 3" 3 "skipped: no Playwright"
t "8 bad arg -> rc 2" 2 "usage" --nope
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
[ "$fails" = 0 ] && echo "all ok" || { echo "$fails failed"; exit 1; }
