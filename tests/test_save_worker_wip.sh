#!/bin/bash
# Offline tests for tools/save-worker-wip (#326). Real git on a local
# bare "remote" in a temp dir; as-worker is a fake that runs the
# command as me. S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/save-worker-wip"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=test@users.noreply.github.com
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=test@users.noreply.github.com
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
cat >"$T/aw" <<'X'
#!/bin/bash
# fake as-worker USER STEP CMD...
echo "aw $1 $2" >>"$AWLOG"; shift 2; exec "$@"
X
chmod +x "$T/aw"
export AS_WORKER=$T/aw AWLOG=$T/awlog SAVE_WIP_CHECKOUT=$T/co
mkrepo() { # BRANCH: fresh remote + checkout on BRANCH
  rm -rf "$T/remote" "$T/co" "$T/awlog"
  git init -q --bare -b main "$T/remote"
  git clone -q "$T/remote" "$T/co" 2>/dev/null
  ( cd "$T/co" && git checkout -q -b main 2>/dev/null; echo a >f && git add f &&
    git commit -q -m init && git push -q origin main &&
    git checkout -q -B "$1" )
}
run() { OUT=$(bash "$S" "$@" 2>&1); RC=$?; }
rem() { git -C "$T/remote" log --format=%s "$1" 2>/dev/null | head -1; }

B=claude4/260-thing
mkrepo $B; echo b >"$T/co/f"; run claude4 260
chk "1 dirty: committed as WIP (stop-all) and pushed" '[ $RC = 0 ] && [ "$(rem $B)" = "WIP (stop-all)" ] && [[ $OUT == saved:* ]]'
chk "2 ran as the worker via as-worker" 'grep -q "aw claude4 wip-260" "$AWLOG"'
chk "3 work tree clean afterwards, change in the commit" '[ -z "$(git -C $T/co status --porcelain)" ] && [ "$(git -C $T/remote show $B:f)" = b ]'

mkrepo $B; run claude4 260
chk "4 clean, nothing new: no push, no branch" '[ $RC = 0 ] && [[ $OUT == clean* ]] && [ -z "$(rem $B)" ]'

mkrepo $B; ( cd $T/co && echo c >c && git add c && git commit -q -m mine && git push -q origin $B && echo d >d && git add d && git commit -q -m unpushed ); run claude4 260
chk "5 unpushed commit, clean tree: pushed, no WIP commit" '[ $RC = 0 ] && [ "$(rem $B)" = unpushed ] && [[ $OUT == saved:* ]]'

mkrepo $B; ( cd $T/co && echo c >c && git add c && git commit -q -m mine && git push -q origin $B ); run claude4 260
chk "6 all pushed: clean" '[ $RC = 0 ] && [[ $OUT == clean* ]]'

mkrepo $B; echo b >"$T/co/f"; git -C "$T/co" remote set-url origin "$T/nowhere"; run claude4 260
chk "7 push fails: exit 1, failed line, work kept as local commit" '[ $RC = 1 ] && [[ $OUT == *"failed: push"* ]] && [ "$(git -C $T/co log --format=%s -1)" = "WIP (stop-all)" ]'

mkrepo main; echo b >"$T/co/new"; run claude4 260
chk "8 other branch (main): untouched, nothing pushed" '[ $RC = 0 ] && [[ $OUT == clean* ]] && [ -n "$(git -C $T/co status --porcelain)" ]'
mkrepo claude4/26-x; echo b >"$T/co/new"; run claude4 260
chk "9 card 26 branch is not card 260" '[[ $OUT == clean* ]] && [ -n "$(git -C $T/co status --porcelain)" ]'
mkrepo claude5/260-x; echo b >"$T/co/new"; run claude4 260
chk "10 another worker's branch: untouched" '[[ $OUT == clean* ]]'

# 18 (#2229): another worker's branch of the same card is saved
O=claude6/2076-x
mkrepo $O; ( cd $T/co && echo c >c && git add c && git commit -q -m theirs && git push -q origin $O && echo d >d && git add d && git commit -q -m mine )
run claude5 2076
chk "18a other owner, new commit: pushed, names owner" '[ $RC = 0 ] && [ "$(rem $O)" = mine ] && [[ $OUT == "saved: pushed 1 commit(s) to $O (branch of claude6)" ]]'
mkrepo $O; ( cd $T/co && echo c >c && git add c && git commit -q -m theirs && git push -q origin $O && git reset -q --hard main && echo e >e && git add e && git commit -q -m rebased ); R0=$(git -C $T/remote rev-parse $O)
run claude5 2076
chk "18b other owner, rebased: wip/, branch unchanged" '[ $RC = 0 ] && [ "$(rem wip/$O)" = rebased ] && [ "$(git -C $T/remote rev-parse $O)" = $R0 ]'
mkrepo $O; echo b >"$T/co/f"; run claude5 207
chk "18c card 207 is not 2076-x: clean, nothing pushed" '[[ $OUT == clean* ]] && [ -z "$(rem $O)" ]'
mkrepo claude6/207-x; echo b >"$T/co/f"; run claude5 2076
chk "18d branch of card 207, card 2076: clean" '[[ $OUT == clean* ]] && [ -z "$(rem claude6/207-x)" ]'
mkrepo main; echo b >"$T/co/f"; run claude5 2076
chk "18e main: clean" '[[ $OUT == clean* ]]'
mkrepo wip/$O; echo b >"$T/co/f"; run claude5 2076
chk "18f wip/OWNER/CARD-x is not a card branch: clean" '[[ $OUT == clean* ]]'
mkrepo claude6/207-x; echo b >"$T/co/f"; ok=1 run claude5 2076
chk "18g stray ok=1 in env: still clean, no commit" '[[ $OUT == "clean (branch"* ]] && [ -z "$(rem claude6/207-x)" ] && [ "$(git -C $T/co rev-list --count main..HEAD)" = 0 ]'

cat >"$T/slow" <<'X'
#!/bin/bash
sleep 30
X
chmod +x "$T/slow"
mkrepo $B; echo b >"$T/co/f"; t0=$SECONDS
AS_WORKER=$T/slow SAVE_WIP_LIMIT=1 run claude4 260
chk "11 hangs: gives up at the limit, exit 1" '[ $RC = 1 ] && [[ $OUT == *"timed out"* ]] && [ $((SECONDS-t0)) -lt 10 ]'

# 11b: the kill surfaces as rc 1 (not 124/137): still a timeout.
# A fake timeout on PATH waits the whole limit, then returns 1.
mkdir "$T/fb"; printf '#!/bin/bash\nsleep 2; exit 1\n' >"$T/fb/timeout"; chmod +x "$T/fb/timeout"
mkrepo $B; echo b >"$T/co/f"
PATH=$T/fb:$PATH SAVE_WIP_LIMIT=2 run claude4 260
chk "11b kill seen as rc 1: still says timed out after 2s" '[ $RC = 1 ] && [ "$OUT" = "failed: timed out after 2s" ]'
# 11c: a slow pre-push hook (test lock wait) must not delay the save
mkrepo $B; echo b >"$T/co/f"
printf '#!/bin/bash\nsleep 30\n' >"$T/co/.git/hooks/pre-push"; chmod +x "$T/co/.git/hooks/pre-push"
t0=$SECONDS; run claude4 260
chk "11c pre-push hook skipped: saved fast" '[ $RC = 0 ] && [[ $OUT == saved:* ]] && [ $((SECONDS-t0)) -lt 10 ]'
chk "11d default limit is 60" 'grep -q "SAVE_WIP_LIMIT:-60" "$S"'

# 13: untracked files are never committed or pushed (rule 8)
mkrepo $B; echo b >"$T/co/f"; echo s >"$T/co/secret1"; echo s >"$T/co/secret2"; run claude4 260
chk "13 untracked: not in the commit, not pushed, counted" '[ $RC = 0 ] && [[ $OUT == "saved: "*", 2 untracked not saved" ]] && ! git -C $T/remote show $B:secret1 >/dev/null 2>&1 && [ -f $T/co/secret1 ] && [ "$(git -C $T/co ls-files --others | wc -l)" = 2 ]'
mkrepo $B; echo s >"$T/co/secret1"; run claude4 260
chk "14 only untracked: clean, nothing pushed, counted" '[ $RC = 0 ] && [ "$OUT" = "clean, 1 untracked not saved" ] && [ -z "$(rem $B)" ]'
chk "15 script never uses git add -A" '! grep -q "add -A" "$S"'

# 16 (#1544): rebased branch: PR branch untouched, saved to wip/
mkrepo $B; ( cd $T/co && echo c >c && git add c && git commit -q -m mine && git push -q origin $B && git reset -q --hard main && echo e >e && git add e && git commit -q -m rebased ); R0=$(git -C $T/remote rev-parse $B)
run claude4 260
chk "16 rebased: rc 0, saved to wip/, PR branch unchanged" '[ $RC = 0 ] && [[ $OUT == "saved: pushed to wip/$B (rebased; PR branch unchanged)" ]] && [ "$(rem wip/$B)" = rebased ] && [ "$(git -C $T/remote rev-parse $B)" = $R0 ]'
run claude4 260
chk "16b repeat (wip exists, rebased again): still saved" '[ $RC = 0 ] && [[ $OUT == saved:* ]]'
( cd $T/co && git commit -q --amend -m rebased2 )
run claude4 260
chk "16c wip diverged (rebased again): force-updated" '[ $RC = 0 ] && [ "$(rem wip/$B)" = rebased2 ] && [ "$(git -C $T/remote rev-parse $B)" = $R0 ]'

run claude4 abc; R1=$RC; run bob 260; R2=$RC; run claude4; R3=$RC
chk "12 bad usage -> exit 2" '[ $R1$R2$R3 = 222 ]'
# 17 (#1544): origin/B is an ancestor of HEAD but the PR branch push is
# refused (hook): not a rebase, so no wip ref: rc 1, failed: push
mkrepo $B; ( cd $T/co && echo c >c && git add c && git commit -q -m mine && git push -q origin $B && echo d >d && git add d && git commit -q -m next )
printf '#!/bin/sh\nwhile read o n r; do [ "$r" = "refs/heads/%s" ] && exit 1; done; exit 0\n' "$B" >"$T/remote/hooks/pre-receive"; chmod +x "$T/remote/hooks/pre-receive"
run claude4 260
chk "17 ancestor but push refused: rc 1, failed: push, no wip ref" '[ $RC = 1 ] && [[ $OUT == *"failed: push"* ]] && [ -z "$(rem wip/$B)" ]'
echo "---"; echo "passed $P, failed $F"
[ $F = 0 ]
