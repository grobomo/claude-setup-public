#!/bin/bash
# Tests for install-console-runner.sh (#1304). No root needed.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/install-console-runner.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
bad() { echo "FAIL $1"; fail=$((fail+1)); }
inst() { CR_ROOT=$1 sh "$S" "${@:2}" >"$T/out" 2>"$T/err"; }
tree_hash() { find "$1" -type f -exec sha256sum {} + | sort | sha256sum; }

mkdir "$T/a"
if inst "$T/a" --dry-run && [ -z "$(ls -A "$T/a")" ] && grep -q "dry run" "$T/out"
then ok "dry run writes nothing"; else bad "dry run writes nothing"; fi

inst "$T/a"
if [ "$(stat -c %a "$T/a/var/lib/console-runner")" = 700 ] &&
  grep -Eq "^IMAGE=.*@sha256:[0-9a-f]{64}$" "$T/a/etc/console-runner/image.conf" &&
  [ -f "$T/a/usr/local/lib/console-runner/console_runner.py" ]
then ok "install creates state 0700, pinned image.conf, code"
else bad "install creates state 0700, pinned image.conf, code"; fi

h1=$(tree_hash "$T/a")
if inst "$T/a" && [ "$h1" = "$(tree_hash "$T/a")" ]
then ok "second run succeeds and changes nothing"
else bad "second run succeeds and changes nothing"; fi

mkdir -p "$T/b/etc/console-runner" "$T/victim"
ln -s "$T/victim/x" "$T/b/etc/console-runner/image.conf"
if ! inst "$T/b" && grep -q "refusing symlink" "$T/err" &&
  [ ! -e "$T/victim/x" ] && [ ! -e "$T/b/var" ] && [ ! -e "$T/b/usr" ]
then ok "symlinked file: refused, nothing written"
else bad "symlinked file: refused, nothing written"; fi

mkdir -p "$T/c/var" "$T/victim2"
ln -s "$T/victim2" "$T/c/var/lib"
if ! inst "$T/c" && [ -z "$(ls -A "$T/victim2")" ]
then ok "symlinked parent: refused, nothing written"
else bad "symlinked parent: refused, nothing written"; fi

ln -s "$T/a" "$T/rootlink"
if ! inst "$T/rootlink"; then ok "symlinked root: refused"
else bad "symlinked root: refused"; fi

if [ "$(id -u)" != 0 ]; then
  if ! sh "$S" >/dev/null 2>&1; then ok "non-root real run refused"
  else bad "non-root real run refused"; fi
fi

mkdir "$T/d" "$T/copy"
cp "$S" "$D/console_runner.py" "$T/copy/"
sed 's/@sha256:[0-9a-f]*/:latest/' "$D/Containerfile" > "$T/copy/Containerfile"
if ! CR_ROOT=$T/d sh "$T/copy/install-console-runner.sh" >/dev/null 2>&1 &&
  [ -z "$(ls -A "$T/d")" ]
then ok "tag-pinned image refused"; else bad "tag-pinned image refused"; fi

if grep -Eq "^FROM [a-z0-9./-]+@sha256:[0-9a-f]{64}$" "$D/Containerfile"
then ok "Containerfile FROM is a digest"
else bad "Containerfile FROM is a digest"; fi

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
