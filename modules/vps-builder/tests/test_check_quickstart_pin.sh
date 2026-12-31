#!/bin/bash
# Tests check-quickstart-pin (#4307) in a temp git repo.
# shellcheck disable=SC2034,SC2016
HERE=$(cd "$(dirname "$0")/.." && pwd); S=$HERE/check-quickstart-pin
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out"; fail=$((fail+1)); fi; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
R=$T/r; mkdir -p "$R/wiki/howto" "$R/modules/vps-builder/roles/a" "$R/modules/other"
g() { git -C "$R" "$@"; }
g init -q -b main
printf '## 5. Claude on the VPS itself\n' > "$R/wiki/howto/set-up-new-vps.md"
echo one > "$R/modules/vps-builder/roles/a/t.yml"; echo x > "$R/modules/other/f"
printf 'V=0\nW=0\n' > "$R/wiki/howto/customer-quickstart.md"
g add -A; g commit -qm c1
P=$(g rev-parse HEAD)
printf 'V=%s\nW=%s\n' "$(echo "$P" | cut -c1-20)" "$(echo "$P" | cut -c21-)" > "$R/wiki/howto/customer-quickstart.md"
g commit -qam c2
# fake gh (#4473): prints $T/ci/SHA for "run list --commit SHA", else []
mkdir -p "$T/ci"; OKJ='[{"name":"a","status":"completed","conclusion":"success"},{"name":"b","status":"completed","conclusion":"success"}]'
cat > "$T/gh" <<'F'
#!/bin/bash
while [ $# -gt 0 ]; do [ "$1" = --commit ] && sha=$2; shift; done
cat "$CI/$sha" 2>/dev/null || echo '[]'
F
chmod +x "$T/gh"; export CI=$T/ci
run() { out=$(QP_GH=$T/gh QP_REPO=$R python3 -I "$S" "$@" 2>&1); rc=$?; }
g update-ref refs/remotes/origin/main HEAD
run
check "equal tree: exit 0, prints pin" '[ $rc -eq 0 ] && [ "$out" = "$P" ]'
echo two > "$R/modules/vps-builder/roles/a/t.yml"; echo y > "$R/modules/other/f"
g commit -qam c3; g update-ref refs/remotes/origin/main HEAD
run
check "role edit after pin: listed, exit 1, other paths not" '[ $rc -eq 1 ] && [ "$out" = "modules/vps-builder/roles/a/t.yml" ]'
echo 'edited' >> "$R/wiki/howto/customer-quickstart.md"; g commit -qam c4
g update-ref refs/remotes/origin/main HEAD
run
check "quickstart-only edit is not listed" '[ $rc -eq 1 ] && [ "$out" = "modules/vps-builder/roles/a/t.yml" ]'
H=$(g rev-parse HEAD)
before=$(cat "$R/wiki/howto/customer-quickstart.md")
run
check "no --bump writes nothing" '[ "$(cat "$R/wiki/howto/customer-quickstart.md")" = "$before" ]'
run --bump
check "no run on the builder commit: refused, exit 2, unchanged" '[ $rc -eq 2 ] && echo "$out" | grep -q "no CI run" && echo "$out" | grep -q "$(g log -1 --format=%H HEAD~1)" && [ "$(cat "$R/wiki/howto/customer-quickstart.md")" = "$before" ]'
B=$(g log -1 --format=%H HEAD~1)
echo '[{"name":"a","status":"completed","conclusion":"success"},{"name":"lint","status":"completed","conclusion":"failure"}]' > "$T/ci/$B"
run --bump
check "a failed run: refused, names the run, unchanged" '[ $rc -eq 2 ] && echo "$out" | grep -q "lint" && [ "$(cat "$R/wiki/howto/customer-quickstart.md")" = "$before" ]'
echo '[{"name":"a","status":"completed","conclusion":"cancelled"}]' > "$T/ci/$B"
run --bump
check "a cancelled run: refused" '[ $rc -eq 2 ] && [ "$(cat "$R/wiki/howto/customer-quickstart.md")" = "$before" ]'
echo '[{"name":"a","status":"in_progress","conclusion":""}]' > "$T/ci/$B"
run --bump
check "a run still going: refused" '[ $rc -eq 2 ]'
echo "$OKJ" > "$T/ci/$B"
run --ci
check "--ci all green on the builder commit (newer commit outside PATHS): exit 0, writes nothing" '[ $rc -eq 0 ] && echo "$out" | grep -q "$B" && [ "$(cat "$R/wiki/howto/customer-quickstart.md")" = "$before" ]'
echo '[]' > "$T/ci/$B"
run --ci
check "--ci no run: exit 2" '[ $rc -eq 2 ]'
echo "$OKJ" > "$T/ci/$B"
run --bump
check "--bump rewrites V and W" '[ $rc -eq 0 ] && grep -qx "V=${H:0:20}" "$R/wiki/howto/customer-quickstart.md" && grep -qx "W=${H:20}" "$R/wiki/howto/customer-quickstart.md" && grep -qx edited "$R/wiki/howto/customer-quickstart.md"'
g commit -qam c5; g update-ref refs/remotes/origin/main HEAD
run
check "after bump: exit 0" '[ $rc -eq 0 ] && [ "$out" = "$H" ]'
echo '## 4. only' > "$R/wiki/howto/set-up-new-vps.md"; g commit -qam c6
g update-ref refs/remotes/origin/main HEAD; echo "$OKJ" > "$T/ci/$(g rev-parse HEAD)"
cp "$R/wiki/howto/customer-quickstart.md" "$T/q"
run --bump
check "target guide without part 5: refused, exit 2, unchanged" '[ $rc -eq 2 ] && cmp -s "$T/q" "$R/wiki/howto/customer-quickstart.md"'
g checkout -q -b side; echo z > "$R/modules/other/z"; g add -A; g commit -qm side
run --bump HEAD
check "target not on origin/main: refused" '[ $rc -eq 2 ] && echo "$out" | grep -q "not on origin/main"'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
