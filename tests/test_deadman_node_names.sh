#!/usr/bin/env bash
# #2849: node names must be short labels.
# n1 passes; dotted, IP, upper-case and
# 17-char names refuse in every script
# with no call; the GitHub check never
# copies a bad name into an issue.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
D=$R/modules/deadman
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
# fake ssh: logs a call, exits 0
printf '#!/bin/sh\necho call >>%s/ssh.log\ncat >/dev/null\n' "$T" >"$T/ssh"
chmod +x "$T/ssh"
BAD="node.a 203.0.113.5 Node1 abcdefghijklmnopq"
run_beat() { # $1 self $2 peer-name
  printf 'n1 T 20\n%s T 20\n' "$2" >"$T/peers"
  rm -f "$T/ssh.log"
  GROUP_PEERS=$T/peers GROUP_SELF=$1 GROUP_SSH=$T/ssh \
    python3 -I "$D/group-beat" 2>"$T/err"
}
run_beat n1 n2; r=$?
[ $r = 0 ] && [ -s "$T/ssh.log" ] && ok "group-beat n1" || no "group-beat n1 rc=$r"
for b in $BAD; do
  for mode in self peer; do
    if [ $mode = self ]; then run_beat "$b" n2; else run_beat n1 "$b"; fi
    r=$?
    if [ $r != 0 ] && [ ! -e "$T/ssh.log" ] && [ "$(wc -l <"$T/err")" = 1 ]; then
      ok "group-beat refuses $mode $b"
    else no "group-beat $mode $b rc=$r"; fi
  done
done
# check-group-peers
for b in n1 $BAD; do
  printf 'n1 T 20\n%s T 20\n' "$b" >"$T/peers"
  [ "$b" = n1 ] && printf 'n1 T 20\nn2 T 20\n' >"$T/peers"
  GROUP_PEERS=$T/peers GROUP_SELF=n1 python3 -I "$D/check-group-peers" >/dev/null 2>"$T/err"; r=$?
  if [ "$b" = n1 ]; then [ $r = 0 ] && ok "check-group-peers n1" || no "check-group-peers n1 $(cat "$T/err")"
  elif [ $r = 1 ] && grep -q 'bad node name' "$T/err"; then ok "check-group-peers refuses $b"
  else no "check-group-peers $b rc=$r"; fi
  printf 'n1 T 20\n' >"$T/peers"
  GROUP_PEERS=$T/peers GROUP_SELF=$b python3 -I "$D/check-group-peers" >/dev/null 2>"$T/err"; r=$?
  [ "$b" = n1 ] && continue
  grep -q 'bad GROUP_SELF' "$T/err" && [ $r = 1 ] && ok "check-group-peers refuses GROUP_SELF $b" || no "check-group-peers GROUP_SELF $b"
done
# github-beat: a bad GROUP_SELF makes no call
# (API points at a closed port; a call
# would fail with a different message).
echo tok >"$T/tok"; chmod 600 "$T/tok"
echo "$T/tok o/r 1" >"$T/gb"
for b in $BAD; do
  GROUP_GITHUB_BEAT=$T/gb GROUP_SELF=$b DEADMAN_GITHUB_API=http://127.0.0.1:9 \
    python3 -I "$D/github-beat" 2>"$T/err"; r=$?
  [ $r = 1 ] && grep -q 'GROUP_SELF missing or bad' "$T/err" && [ "$(wc -l <"$T/err")" = 1 ] \
    && ok "github-beat refuses $b" || no "github-beat $b: $(cat "$T/err")"
done
# checker: beats() and issue text
python3 -I - "$D/github/check-beat-comments.py" <<'PY' && ok "checker drops bad names" || no "checker"
import importlib.util, sys, json
s = importlib.util.spec_from_file_location("c", sys.argv[1]); c = importlib.util.module_from_spec(s); s.loader.exec_module(c)
names = ["n1", "node.a", "203.0.113.5", "Node1", "abcdefghijklmnopq"]
cm = [{"body": "<!-- beat:%s -->" % n, "updated_at": "2026-01-01T00:00:00Z"} for n in names]
posted = []
def fake(method, url, token, obj=None):
    if method == "GET":
        return cm if "/comments" in url else [{"number": 9, "body": "<!-- deadman-key:group-node.a -->"}]
    posted.append(json.dumps(obj))
c.call = fake
import os
os.environ.update(GITHUB_TOKEN="t", GITHUB_REPOSITORY="o/r", BEAT_ISSUE="1", GROUP_WATCH_NOW="1999999999")
assert list(c.beats(cm)) == ["n1"], c.beats(cm)
c.main()
blob = " ".join(posted)
assert posted, "no alert at all"
for n in names[1:]:
    assert n not in blob, (n, blob)
PY
exit $fail
