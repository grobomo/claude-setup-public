#!/bin/bash
# Tests for uninstall-console-runner.sh (#3531). No root needed.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
I=$D/install-console-runner.sh
S=${UNINSTALL:-$D/uninstall-console-runner.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
bad() { echo "FAIL $1"; fail=$((fail+1)); }
inst() { CR_ROOT=$1 sh "$I" >/dev/null 2>&1; }
unin() { CR_ROOT=$1 sh "$S" "${@:2}" >"$T/out" 2>"$T/err"; }

mkdir "$T/a"; inst "$T/a"
if unin "$T/a" && [ -z "$(find "$T/a" -type f)" ] &&
  [ ! -e "$T/a/var/lib/console-runner" ] && [ ! -e "$T/a/etc/console-runner" ] &&
  [ ! -e "$T/a/usr/local/lib/console-runner" ]
then ok "uninstall removes every file and the three dirs"
else bad "uninstall removes every file and the three dirs"; fi

if unin "$T/a"; then ok "second uninstall exits 0"
else bad "second uninstall exits 0"; fi

mkdir "$T/b"; inst "$T/b"
before=$(find "$T/b" | sort | sha256sum)
if unin "$T/b" --dry-run && [ "$before" = "$(find "$T/b" | sort | sha256sum)" ] &&
  grep -q "would remove $T/b/var/lib/console-runner\$" "$T/out" &&
  grep -q "would remove $T/b/etc/console-runner\$" "$T/out" &&
  grep -q "would remove $T/b/usr/local/lib/console-runner\$" "$T/out"
then ok "dry run removes nothing and names each path"
else bad "dry run removes nothing and names each path"; fi

mkdir -p "$T/c/var/lib/console-runner" "$T/c/usr" "$T/victim"
echo keep > "$T/victim/f"
ln -s "$T/victim" "$T/c/etc"; mkdir -p "$T/c2/etc" "$T/c2/var/lib/console-runner"
ln -s "$T/victim" "$T/c2/etc/console-runner"
if ! unin "$T/c2" && grep -q "refusing symlink" "$T/err" &&
  [ -f "$T/victim/f" ] && [ -d "$T/c2/var/lib/console-runner" ]
then ok "symlinked etc/console-runner: refused, victim and other paths kept"
else bad "symlinked etc/console-runner: refused, victim and other paths kept"; fi
if ! unin "$T/c" && [ -f "$T/victim/f" ]
then ok "symlinked parent: refused, victim kept"
else bad "symlinked parent: refused, victim kept"; fi

if [ "$(id -u)" != 0 ]; then
  if sh "$S" --dry-run >"$T/out" 2>&1 && grep -q "would remove user console-runner" "$T/out"
  then ok "dry run without CR_ROOT and root names the user"
  else bad "dry run without CR_ROOT and root names the user"; fi
  if ! sh "$S" >/dev/null 2>&1; then ok "non-root real run refused"
  else bad "non-root real run refused"; fi
fi

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
