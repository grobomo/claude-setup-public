#!/bin/bash
# shellcheck disable=SC2016
# #1587: files_overlap reads main...PR from a local cache repo fetched
# over git, not the REST compare. Fixture: a local "remote" with main,
# a PR head touching a.txt, and main moving on b.txt (disjoint) or a.txt
# (overlap). A fake gh counts calls: 0 on the git path; with a bad head
# sha the fetch fails, REST is tried (fake gh fails) -> None.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@x GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@x
R=$T/remote.git
git init -q --bare -b main "$R"
git -C "$R" config uploadpack.allowAnySHA1InWant true
W=$T/w
git clone -q "$R" "$W" 2>/dev/null
cd "$W" || exit 1
git checkout -q -b main 2>/dev/null
echo 0 >a.txt; echo 0 >b.txt; git add .; git commit -qm base
BASE=$(git rev-parse HEAD)
git checkout -q -b pr; echo 1 >a.txt; git commit -qam pr
PR=$(git rev-parse HEAD)
git push -q "$R" main pr 2>/dev/null
cat >"$T/gh" <<EOF
#!/bin/bash
echo "\$*" >>"$T/gh.log"
exit 1
EOF
chmod +x "$T/gh"; : >"$T/gh.log"
export STATE_DIR=$T/st FILES_GIT_REMOTE=$R
ov() { python3 -I - "$D" "$T/gh" "$1" <<'P'
import sys, importlib.machinery, importlib.util
d, gh, head = sys.argv[1:]
l = importlib.machinery.SourceFileLoader("s", d + "/tools/route-merge-green-prs")
sys.path.insert(0, d + "/tools")
sp = importlib.util.spec_from_loader("s", l); m = importlib.util.module_from_spec(sp)
l.exec_module(m)
print(m.files_overlap(gh, "o/r", head))
P
}
# main moves on b.txt: disjoint
git checkout -q main; echo 1 >b.txt; git commit -qam mainb; git push -q "$R" main 2>/dev/null
t "disjoint -> False" '[ "$(ov $PR)" = False ]'
t "git path made 0 gh calls" '[ ! -s "$T/gh.log" ]'
# main also touches a.txt: overlap
echo 2 >a.txt; git commit -qam maina; git push -q "$R" main 2>/dev/null
t "overlap -> True" '[ "$(ov $PR)" = True ]'
t "overlap: 0 gh calls" '[ ! -s "$T/gh.log" ]'
t "missing head -> None, REST fallback tried" '[ "$(ov 0123456789abcdef0123456789abcdef01234567)" = None ] && [ -s "$T/gh.log" ]'
export FILES_GIT_REMOTE=off; : >"$T/gh.log"
t "remote off -> REST only" '[ "$(ov $PR)" = None ] && [ -s "$T/gh.log" ]'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
