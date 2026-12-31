#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4568: customer-backup.md after a rebuild: step 7 has one box
# "ssh-keygen -R ${S#*@}" before the pointer to quickstart step 6; no
# box line ends in a backslash; the step 8 and 9 boxes run with a stub
# ssh in a fake home and bring a removed file back. ssh-keygen -R is
# never run (#4195). Step 9 runs in a bash with B unset (#4634). PAGE overrides the page (mutations).
# Usage: bash tests/test_customer_backup_rebuild.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
PAGE=${PAGE:-$D/wiki/howto/customer-backup.md}
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }

# step N text: lines of "### N. " up to the next "### "
step() { awk -v n="$1" '/^### /{p=($0 ~ "^### " n "\\. ")} p' "$PAGE"; }
# box lines of step N, in order
boxes() { step "$1" | awk '/^```/{b=!b; next} b'; }

bl=$(awk '/^```/{b=!b; next} b && /\\$/ {print NR": "$0}' "$PAGE")
[ -z "$bl" ] && ok "no box line ends in a backslash" || { echo "$bl"; bad "box line ends in a backslash"; }

if [ "$(boxes 7 | grep -cxF 'ssh-keygen -R ${S#*@}')" = 1 ]; then ok "step 7 has the ssh-keygen -R box"
else bad "step 7 lacks the ssh-keygen -R box"; fi
a=$(step 7 | grep -nF 'ssh-keygen -R' | head -1 | cut -d: -f1)
b=$(step 7 | grep -nF 'quickstart step 6' | head -1 | cut -d: -f1)
if [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ]; then ok "box comes before the step 6 pointer"
else bad "box not before the quickstart step 6 pointer"; fi
step 7 | grep -qi 'fingerprint' && ok "step 7 mentions the fingerprint" || bad "step 7 no fingerprint line"

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/home/.ssh" "$T/remote/docs"
echo data > "$T/remote/docs/a.txt"
# stub ssh: drop "-i KEY HOST", run the remote command in the fake remote home
cat > "$T/bin/ssh" <<'STUB'
#!/bin/bash
[ "$1" = -t ] && { echo "stub: -t not allowed" >&2; exit 9; }
[ "$1" = -i ] || { echo "stub: no -i" >&2; exit 9; }
shift 3
HOME=$FAKE_REMOTE exec bash -c "$1"
STUB
chmod +x "$T/bin/ssh"
export PATH="$T/bin:$PATH" FAKE_REMOTE="$T/remote" HOME="$T/home"
S=user@192.0.2.7; export S
boxes 8 > "$T/s8"; boxes 9 > "$T/s9"
bash -c ". $T/s8; printf %s \"\$B\" > $T/B" && B=$(cat "$T/B") || B=
if [ -n "$B" ] && tar tzf "$B" 2>/dev/null | grep -q 'docs/a.txt'; then ok "step 8 boxes make the archive"
else bad "step 8 boxes made no archive"; fi
rm -rf "$T/remote/docs"
# step 9 in a new bash: only S, HOME, PATH set; B and T unset (#4634)
env -i S="$S" HOME="$HOME" PATH="$PATH" FAKE_REMOTE="$FAKE_REMOTE" bash -c ". $T/s9" >/dev/null && [ "$(cat "$T/remote/docs/a.txt" 2>/dev/null)" = data ] \
  && ok "step 9 boxes bring the file back" || bad "file not back after step 9"
echo "failures: $fails"
[ "$fails" = 0 ]
