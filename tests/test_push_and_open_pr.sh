#!/usr/bin/env bash
# tools/push-and-open-pr: detached push then PR (#3752)
cd "$(dirname "$0")/.." || exit 1
T=$PWD/tools/push-and-open-pr
pass=0 fail=0
ok() { echo "PASS  $1"; pass=$((pass+1)); }
no() { echo "FAIL  $1"; fail=$((fail+1)); }
W=$(mktemp -d); export TMPDIR=$W; trap 'rm -rf "$W"' EXIT
mkdir "$W/bin"
cat > "$W/bin/gh" <<'GH'
#!/bin/bash
echo "$*" >> "$GHLOG"
case "$1 $2" in
 "pr list") ;;
 "pr create") echo "https://example.invalid/o/r/pull/77";;
esac
GH
chmod +x "$W/bin/gh"
export GHLOG=$W/gh.log PATH=$W/bin:$PATH
mk() { # DIR HOOKBODY
  git init -q --bare "$1.git"
  git init -q "$1"; git -C "$1" config user.email a@b
  git -C "$1" config user.name a
  git -C "$1" remote add origin "$1.git"
  git -C "$1" commit -q --allow-empty -m x
  git -C "$1" checkout -q -b br
  printf '#!/bin/bash\n%s\n' "$2" > "$1/.git/hooks/pre-push"
  chmod +x "$1/.git/hooks/pre-push"
}
echo body > "$W/body.md"
mk "$W/r1" 'sleep 3; echo "$@" > '"$W"'/hookargs'
cd "$W/r1" || exit 1
s=$(date +%s.%N)
# the caller runs in its own session; after it returns we kill
# its whole process group (parent shell exits): the job must live
# shellcheck disable=SC2016
setsid bash -c '"$0" br "My title" "$1" > "$2"; echo $$ > "$2.pid"' "$T" "$W/body.md" "$W/st1" &
for _ in $(seq 1 50); do [ -s "$W/st1.pid" ] && break; sleep 0.1; done
kill -TERM -- "-$(cat "$W/st1.pid")" 2>/dev/null
e=$(date +%s.%N); ST=$(cat "$W/st1")
if awk "BEGIN{exit !($e-$s<1)}" && [ -f "$ST" ]
then ok "returns in under 1 s with a status path"
else no "slow or no status file"; fi
for _ in $(seq 1 100); do
  case $(cat "$ST") in pr*) break;; esac; sleep 0.2; done
if [ "$(cat "$ST")" = "pr 77" ]
then ok "status says 'pr 77' after the hook"
else no "status: $(cat "$ST")"; fi
if grep -q "pr create.*--title My title.*--body-file $W/body.md" "$GHLOG"
then ok "gh got title and body file"
else no "gh log: $(cat "$GHLOG")"; fi
if git --git-dir="$W/r1.git" rev-parse -q --verify br >/dev/null
then ok "branch reached the remote"; else no "branch not pushed"; fi
if grep -v '^#' "$T" | grep -q -- '--no-verify'
then no "tool uses --no-verify"; else ok "never --no-verify"; fi
# failing hook
: > "$GHLOG"
mk "$W/r2" 'exit 1'
cd "$W/r2" || exit 1
ST=$("$T" br T "$W/body.md")
for _ in $(seq 1 50); do
  [ "$(cat "$ST")" = running ] || break; sleep 0.2; done
if [ "$(cat "$ST")" = "failed: push" ] && [ ! -s "$GHLOG" ]
then ok "failing hook: 'failed: push', no gh call"
else no "fail case: $(cat "$ST") / $(cat "$GHLOG")"; fi
# --wait STATUSFILE (#3773)
mk "$W/r3" 'exit 0'
cd "$W/r3" || exit 1
ST=$("$T" br T "$W/body.md")
out=$("$T" --wait "$ST"); rc=$?
if [ $rc -eq 0 ] && [ "$out" = "pr 77" ]
then ok "--wait: passing push exits 0, prints 'pr 77'"
else no "--wait pass: rc=$rc out=$out"; fi
# shellcheck disable=SC2016
mk "$W/r4" 'for i in $(seq 1 60); do echo "hook line $i"; done; exit 1'
cd "$W/r4" || exit 1
ST=$("$T" br T "$W/body.md")
out=$("$T" --wait "$ST"); rc=$?
if [ $rc -eq 1 ] && grep -q "failed: push" <<<"$out" \
  && grep -q "hook line 60" <<<"$out" \
  && ! grep -q "hook line 5$" <<<"$out"
then ok "--wait: refused push exits 1 with last 40 log lines"
else no "--wait refused: rc=$rc out=$out"; fi
mk "$W/r5" 'sleep 4'
cd "$W/r5" || exit 1
ST=$("$T" br T "$W/body.md")
out=$(PUSH_WAIT_S=1 "$T" --wait "$ST"); rc=$?
if [ $rc -eq 3 ] && grep -q "still running" <<<"$out"
then ok "--wait: slow hook with PUSH_WAIT_S=1 exits 3"
else no "--wait slow: rc=$rc out=$out"; fi
# body file the caller does not own (#3786)
: > "$GHLOG"
mk "$W/r6" 'exit 0'
cd "$W/r6" || exit 1
if [ -O /etc/os-release ]; then echo "SKIP  test user owns /etc/os-release"
else
  out=$("$T" br T /etc/os-release 2>&1); rc=$?
  if [ $rc -eq 2 ] && grep -q "body file not yours" <<<"$out" \
    && ! git --git-dir="$W/r6.git" rev-parse -q --verify br >/dev/null \
    && [ ! -s "$GHLOG" ]
  then ok "foreign body file: exit 2, no push, no gh call"
  else no "foreign body: rc=$rc out=$out gh=$(cat "$GHLOG")"; fi
fi
# status via STATUSFILE.tmp then mv -f (#3786)
mkdir "$W/mvbin"
# shellcheck disable=SC2016
printf '#!/bin/bash\necho "$*" >> "$MVLOG"\nexec /usr/bin/mv "$@"\n' > "$W/mvbin/mv"
chmod +x "$W/mvbin/mv"
export MVLOG=$W/mv.log
for c in "pass:exit 0:pr 77" "fail:exit 1:failed: push"; do
  IFS=: read -r n h want <<<"$c"
  : > "$MVLOG"
  mk "$W/m$n" "$h"
  cd "$W/m$n" || exit 1
  ST=$(PATH=$W/mvbin:$PATH "$T" br T "$W/body.md")
  "$T" --wait "$ST" >/dev/null
  if [ "$(cat "$ST")" = "$want" ] && grep -qx -- "-f $ST.tmp $ST" "$MVLOG" \
    && [ "$(grep -c -- "-f $ST.tmp $ST" "$MVLOG")" -ge 2 ]
  then ok "'$want' reaches the status file by mv -f from .tmp"
  else no "mv $n: st=$(cat "$ST") log=$(cat "$MVLOG")"; fi
  if [ ! -e "$ST.tmp" ]; then ok "$n run leaves no STATUSFILE.tmp"
  else no "$n run left $ST.tmp"; fi
done
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
