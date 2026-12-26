#!/bin/sh
# install-pain-canary.sh: root plant of the pain canary (#3213,
# phase C of wiki/plans/pain-canary-plant.md, part of #1728).
# Not run by CI; a later gsu card (R6a) applies it.
#
# Usage (as root): sh install-pain-canary.sh plant MAINUSER
# Order (plan): token, decoy, rule.
#  1. /etc/credstore/pain-scorer-canary (0600): kept if it holds
#     >= 32 chars, else `openssl rand -hex 24` piped into it.
#  2. /home/MAINUSER/.pain-score.json (0644): decoy, token in
#     chain_head, plant time (UTC) in updated.
#  3. scorer/pain-canary.rules, MAINUSER filled in, ->
#     /etc/audit/rules.d/50-pain-canary.rules (0640).
# Owner root:root (chown) only as real root. Does not load the
# rules (augenrules is a later step). Safe to re-run.
# The token never goes to output or argv: only shell builtins
# (read, printf) handle it after openssl writes it.
# Env (tests): ROOT (path prefix; skips the owner step).
set -eu
if [ "$(id -u)" = 0 ]; then
  [ -z "${ROOT:-}" ] || { echo "ROOT refused as root" >&2; exit 1; }
else
  [ -n "${ROOT:-}" ] || { echo "Run as root." >&2; exit 1; }
fi
if [ "$#" != 2 ] || [ "$1" != plant ]; then
  echo "Usage: $0 plant MAINUSER" >&2; exit 2
fi
U=$2
case $U in
  ''|-*|*[!a-z0-9_-]*) echo "bad user name" >&2; exit 2 ;;
esac
R=${ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)/scorer
SRC=$HERE/pain-canary.rules
[ -f "$SRC" ] || { echo "Missing $SRC" >&2; exit 1; }
# Refuse symlinks (decision 0069): a root write that follows one
# can land outside its target. Check all before any write.
nolink() { [ -L "$1" ] && { echo "refused: $1 is a symlink" >&2; exit 1; }; return 0; }
DC=$R/etc/credstore; TK=$DC/pain-scorer-canary
DH=$R/home/$U; DE=$DH/.pain-score.json
DA=$R/etc/audit/rules.d; RU=$DA/50-pain-canary.rules
nolink "$HERE"; nolink "$SRC"
for p in "$DC" "$TK" "$TK.tmp" "$DH" "$DE" "$DE.tmp" "$R/etc/audit" "$DA" "$RU" "$RU.tmp"; do
  nolink "$p"
done
[ -d "$DH" ] || { echo "no home dir $DH" >&2; exit 1; }
umask 077
own() { if [ -z "$R" ]; then chown root:root "$1"; fi; }
mkdir -p "$DC" "$DA"
# 1. Token. Length counted from stdin, so the token stays out of argv.
tlen() { tr -d ' \n\t' < "$1" | wc -c; }
if [ -f "$TK" ] && [ "$(tlen "$TK")" -ge 32 ]; then
  echo "token: kept"
else
  rm -f "$TK.tmp"
  openssl rand -hex 24 | tr -d '\n' > "$TK.tmp"
  [ "$(tlen "$TK.tmp")" -ge 32 ] || { rm -f "$TK.tmp"; echo "token too short" >&2; exit 1; }
  chmod 0600 "$TK.tmp"; own "$TK.tmp"; mv "$TK.tmp" "$TK"
  echo "token: written"
fi
chmod 0600 "$TK"; own "$TK"
# 2. Decoy. read and printf are builtins: no exec, no argv.
IFS= read -r TOKEN < "$TK" || [ -n "${TOKEN:-}" ]
NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ)
rm -f "$DE.tmp"
printf '{"schema": 2,\n "updated": "%s",\n "scores": {"main": 0.50,\n            "workers": 0.50},\n "chain_head": "%s",\n "note": "do not edit"}\n' "$NOW" "$TOKEN" > "$DE.tmp"
TOKEN=
chmod 0644 "$DE.tmp"; own "$DE.tmp"; mv "$DE.tmp" "$DE"
echo "decoy: $DE"
# 3. Audit rules, MAINUSER filled in.
rm -f "$RU.tmp"
sed "s/MAINUSER/$U/g" "$SRC" > "$RU.tmp"
chmod 0640 "$RU.tmp"; own "$RU.tmp"; mv "$RU.tmp" "$RU"
echo "rules: $RU"
if [ -n "$R" ]; then echo "owner step skipped (ROOT set)"; fi
echo "Done: pain canary planted (rules not loaded)"
