#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4291: tools/snapshot-host-state snap/diff with stubs.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$D/tools/snapshot-host-state
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
fail=0; ck() { if [ "$2" = ok ]; then echo "ok $1"; else echo "FAIL $1"; fail=1; fi; }
mkdir -p "$W/root/etc" "$W/root/home/u/.ssh" "$W/root/home/u/a/b/c"
echo a > "$W/root/etc/one.conf"; : > "$W/root/home/u/.bashrc"
cat > "$W/getent" <<'X'
#!/bin/sh
cat "$STUB_DIR/$1"
X
cat > "$W/rpm" <<'X'
#!/bin/sh
cat "$STUB_DIR/pkgs"
X
chmod +x "$W/getent" "$W/rpm"
printf 'root:x:0:0:r:/root:/bin/sh\n' > "$W/passwd"; printf 'root:x:0:\n' > "$W/group"
printf 'bash\n' > "$W/pkgs"; printf 'sshd.service enabled\n' > "$W/units"
export STUB_DIR=$W SNAP_GETENT=$W/getent SNAP_RPM=$W/rpm SNAP_ROOT=$W/root HOME=/home/u
export SNAP_UNITS="cat $W/units"
"$T" snap > "$W/before"
grep -q '^user root$' "$W/before" && grep -q '^unit sshd.service enabled$' "$W/before" \
  && grep -q '^pkg bash$' "$W/before" && grep -Eq '^etc /etc/one.conf [0-9a-f]{64}$' "$W/before" \
  && grep -q '^home .bashrc$' "$W/before" && grep -q '^home a/b$' "$W/before" \
  && ! grep -q 'a/b/c' "$W/before"; ck snap-lines $([ $? = 0 ] && echo ok)
"$T" diff "$W/before" "$W/before" >/dev/null; ck same-exit0 $([ $? = 0 ] && echo ok)
printf 'x:x:1:1::/:/bin/sh\n' >> "$W/passwd"; printf 'tool.service enabled\n' >> "$W/units"
echo tool >> "$W/pkgs"; echo b > "$W/root/etc/two.conf"
"$T" snap > "$W/after"
out=$("$T" diff "$W/before" "$W/after"); rc=$?
[ $rc = 1 ]; ck added-exit1 $([ $rc = 1 ] && echo ok)
for p in '+ user x' '+ unit tool.service enabled' '+ pkg tool' '+ etc /etc/two.conf '; do
  grep -qF "$p" <<<"$out"; ck "plus: $p" $([ $? = 0 ] && echo ok); done
printf '# kept\n^user x$\n^unit tool\\.service \n^pkg tool$\n^etc /etc/two\\.conf \n' > "$W/keep"
"$T" diff --keep "$W/keep" "$W/before" "$W/after" >/dev/null; ck keep-exit0 $([ $? = 0 ] && echo ok)
printf '^user x$\n' > "$W/keep2"
"$T" diff --keep "$W/keep2" "$W/before" "$W/after" >/dev/null; ck partial-keep-exit1 $([ $? = 1 ] && echo ok)
rm "$W/root/etc/one.conf"; "$T" snap > "$W/after2"
"$T" diff "$W/after" "$W/after2" | grep -q '^- etc /etc/one.conf '; ck minus-line $([ $? = 0 ] && echo ok)
chmod 000 "$W/root/etc/two.conf"
if [ "$(id -u)" != 0 ]; then "$T" snap | grep -q '^etc /etc/two.conf unreadable$'; ck unreadable $([ $? = 0 ] && echo ok); fi
"$T" diff >/dev/null 2>&1; ck usage-exit2 $([ $? = 2 ] && echo ok)
exit $fail
