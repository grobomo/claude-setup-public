#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4753 (of #1199): the step 8 and step 9 boxes of wiki/howto/customer-backup.md
# are pasted on the phone (iSH, busybox sh), so they must pass in the Alpine
# image pinned in tools/run-quickstart-ish-steps, not only in bash. Each box is
# cut out in page order; a stub ssh drops "-i KEY HOST" and runs the remote
# command with sh in a fake remote home. Step 8 must leave an archive listing
# a file; step 9 runs in a fresh sh (B and T unset) and brings the file back.
# No podman, or an image that cannot run programs: one SKIP line, exit 0.
# PAGE overrides the page (mutations). Usage: bash tests/test_customer_backup_ish.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
PAGE=${PAGE:-$D/wiki/howto/customer-backup.md}
# The pin lives in the driver; read it, never copy it.
IMG=$(sed -n 's/^AIMG=\${QS_ISH_IMAGE:-\(.*\)}$/\1/p' "$D/tools/run-quickstart-ish-steps")
[ -n "$IMG" ] || { echo "FAIL: no Alpine pin in tools/run-quickstart-ish-steps"; exit 1; }
command -v podman >/dev/null 2>&1 || { echo "SKIP: no podman"; exit 0; }
podman run --rm "$IMG" sh -c '/bin/busybox true' >/dev/null 2>&1 \
  || { echo "SKIP: this host cannot run programs in the Alpine image"; exit 0; }

W=$(mktemp -d)
# Files made inside the container belong to sub-uids: remove them in the user namespace.
trap 'podman unshare rm -rf "$W" 2>/dev/null; rm -rf "$W"' EXIT
chmod 755 "$W"
mkdir -p "$W/bin" "$W/home/.ssh" "$W/remote/docs" "$W/boxes"
echo data > "$W/remote/docs/a.txt"

# Boxes of step N, each in its own file boxes/sN.NN, in page order.
awk -v dir="$W/boxes" '
  /^### [0-9]+\. / { split($0, a, /[ .]+/); step=a[2]; next }
  /^```/ { if (!inb) { inb=1; if (step=="8" || step=="9") { n[step]++; f=sprintf("%s/s%s.%02d", dir, step, n[step]) } else f=""; next } else { inb=0; f=""; next } }
  inb && f!="" { print > f }
' "$PAGE"
for s in 8 9; do
  ls "$W"/boxes/s$s.* >/dev/null 2>&1 || { echo "FAIL: no boxes for step $s in $PAGE"; exit 1; }
  cat "$W"/boxes/s$s.* > "$W/step$s"
done
{ cat "$W/step8"; echo; echo 'echo "$B" > /w/B'; } > "$W/run8"

cat > "$W/bin/ssh" <<'STUB'
#!/bin/sh
[ "$1" = -i ] || { echo "stub: no -i" >&2; exit 9; }
shift 3
HOME=$FAKE_REMOTE exec sh -c "$1"
STUB
chmod 755 "$W/bin/ssh"

cat > "$W/drive.sh" <<'EOD'
#!/bin/sh
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
export PATH=/w/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin HOME=/w/home FAKE_REMOTE=/w/remote S=203.0.113.5
cd /w || exit 2
for f in /w/boxes/s*; do sh -n "$f" 2>&1 || bad "syntax: $f"; done
sh /w/run8 2>&1 || bad "step 8 boxes failed"
B=$(cat /w/B 2>/dev/null)
if [ -n "$B" ] && tar tzf "$B" 2>/dev/null | grep -q 'docs/a.txt'; then ok "step 8 boxes make the archive"
else bad "step 8 boxes made no archive"; fi
rm -rf /w/remote/docs
# Step 9 in a fresh sh: only S, HOME, PATH, FAKE_REMOTE set; B and T unset.
env -i S="$S" HOME="$HOME" PATH="$PATH" FAKE_REMOTE="$FAKE_REMOTE" sh /w/step9 2>&1 \
  && [ "$(cat /w/remote/docs/a.txt 2>/dev/null)" = data ] \
  && ok "step 9 boxes bring the file back" || bad "file not back after step 9"
echo "failures: $fails"
[ "$fails" = 0 ]
EOD
chmod 755 "$W/drive.sh"
out=$(podman run --rm -v "$W:/w:Z" "$IMG" sh /w/drive.sh 2>&1); rc=$?
echo "$out"
echo "$out" | grep -qi 'syntax error' && { echo "FAIL: busybox sh rejected a box"; rc=1; }
exit $rc
