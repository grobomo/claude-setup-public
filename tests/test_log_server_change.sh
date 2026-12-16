#!/bin/sh
# Tests for tools/log-server-change (#294). Local bare repo as remote.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
L="python3 -I $D/tools/log-server-change"
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
export GIT_CONFIG_GLOBAL=/dev/null
git init -q --bare -b main "$T/remote.git"
for w in a b; do
  git clone -q "$T/remote.git" "$T/$w" 2>/dev/null
  git -C "$T/$w" checkout -q -b main 2>/dev/null
done
echo tok > "$T/tok"; chmod 600 "$T/tok"
row() { # clone who what [extra]
  $L --repo "$T/$1" --who "$2" --what "$3" --evidence "e" \
    --in-script yes --token-file "$T/tok" $4
}

out=$(row a claude3 "Install tmux"); rc=$?
[ $rc = 0 ] && [ -f "$out" ] && grep -q "In script?: yes" "$out" \
  && ok "row written" || no "row written ($rc $out)"
git -C "$T/remote.git" log --oneline main 2>/dev/null | grep -q "row:" \
  && ok "pushed to remote" || no "pushed to remote"

# two workers, stale clone: rebase makes both rows land
row a claude2 "Edit sshd" >/dev/null
row b claude4 "Add user" >/dev/null; rc=$?
n=$(git -C "$T/remote.git" ls-tree -r --name-only main | wc -l)
[ $rc = 0 ] && [ "$n" = 3 ] && ok "stale clone rebases, 3 rows" \
  || no "stale clone ($rc, $n rows)"

# same second, same text: second fails, first row kept
LSC_NOW=1800000000 row a claude3 "Same" >/dev/null
f=$(ls "$T"/a/rows/*same.md)
LSC_NOW=1800000000 $L --repo "$T/a" --who claude3 --what Same \
  --evidence other --in-script yes --token-file "$T/tok" \
  >/dev/null 2>&1; rc=$?
grep -q "^- Evidence: e$" "$f" && [ $rc = 1 ] && ok "no overwrite" \
  || no "no overwrite (rc $rc)"

chmod 644 "$T/tok"; row a claude3 "Wide token" >/dev/null 2>"$T/err"; rc=$?
[ $rc = 1 ] && grep -q "mode 600" "$T/err" \
  && ok "token 644 refused" || no "token 644 ($rc)"
chmod 600 "$T/tok"
! ls -d "$T/a/rows"/*wide-token* >/dev/null 2>&1 && ok "refused before writing" \
  || no "row written despite bad token"

$L --repo "$T/a" --who "bad who" --what x --evidence e --in-script yes \
  --no-push 2>/dev/null; [ $? = 2 ] && ok "bad --who" || no "bad --who"
$L --repo "$T/a" --who w --what x --evidence e --in-script maybe \
  --no-push 2>/dev/null; [ $? = 2 ] && ok "bad --in-script" || no "bad --in-script"
$L --repo "$T/a" --who w --what x --evidence e --in-script "no:" \
  --no-push 2>/dev/null; [ $? = 2 ] && ok "no: needs reason" || no "no: reason"
$L --repo "$T/a" --who w --what "$(printf 'a\nb')" --evidence e \
  --in-script yes --no-push 2>/dev/null; [ $? = 2 ] && ok "multi-line refused" || no "multi-line"
$L --repo "$T/none" --who w --what x --evidence e --in-script yes \
  --no-push 2>/dev/null; [ $? = 1 ] && ok "not a clone" || no "not a clone"
$L --repo "$T/a" --who w --what x --evidence e --in-script yes \
  --token-file "$T/missing" 2>/dev/null; [ $? = 1 ] && ok "missing token" || no "missing token"

# the token never appears in argv of the tool's source
grep -q 'argv.*tok\|"-c".*tok' "$D/tools/log-server-change" \
  && no "token near argv" || ok "token not in argv"
[ $fail = 0 ] && echo "all passed"; exit $fail
