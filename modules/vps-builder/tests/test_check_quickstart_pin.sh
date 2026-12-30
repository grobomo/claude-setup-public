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
run() { out=$(QP_REPO=$R python3 -I "$S" "$@" 2>&1); rc=$?; }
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
check "--bump rewrites V and W" '[ $rc -eq 0 ] && grep -qx "V=${H:0:20}" "$R/wiki/howto/customer-quickstart.md" && grep -qx "W=${H:20}" "$R/wiki/howto/customer-quickstart.md" && grep -qx edited "$R/wiki/howto/customer-quickstart.md"'
g commit -qam c5; g update-ref refs/remotes/origin/main HEAD
run
check "after bump: exit 0" '[ $rc -eq 0 ] && [ "$out" = "$H" ]'
echo '## 4. only' > "$R/wiki/howto/set-up-new-vps.md"; g commit -qam c6
g update-ref refs/remotes/origin/main HEAD
cp "$R/wiki/howto/customer-quickstart.md" "$T/q"
run --bump
check "target guide without part 5: refused, exit 2, unchanged" '[ $rc -eq 2 ] && cmp -s "$T/q" "$R/wiki/howto/customer-quickstart.md"'
g checkout -q -b side; echo z > "$R/modules/other/z"; g add -A; g commit -qm side
run --bump HEAD
check "target not on origin/main: refused" '[ $rc -eq 2 ] && echo "$out" | grep -q "not on origin/main"'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
