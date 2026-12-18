#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for tools/ok-carry (#1287, decision 0114) on REAL git repos
# (a bare "origin" plus a clone) with a fake gh. A manager OK of head
# H carries to H2 only when H2 merged main into H and the PR's patch
# is the same: accepted for a plain main merge; refused for an extra
# commit, an evil merge that changes the patch, a rebase (not an
# ancestor), a newer send-back, and no earlier OK.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
# a git hook (pre-push) exports GIT_DIR and friends: without this the
# test would commit into the real repo
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@x GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@x
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
mkdir -p "$T/bin" "$T/tools"
cp "$D/tools/ok-carry" "$D/tools/self-merge-pr" "$D/tools/approve-pr" "$T/tools/"
cat >"$T/bin/gh" <<EOF
#!/bin/bash
case "\$*" in
  *"state,headRefOid"*) printf '{"state":"OPEN","headRefOid":"%s"}\n' "\$(cat "$T/head")" ;;
  *"json comments"*) cat "$T/comments.json" ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$T/bin/gh"
export GH=$T/bin/gh PR_REPO=o/p REVIEW_DIR=$T/rv OKCARRY_REPO=$T/w
OC=$T/tools/ok-carry
g() { [ "$(git -C "$T/w" rev-parse --show-toplevel 2>/dev/null)" = "$T/w" ] || { echo "FAIL: $T/w is not its own repo"; exit 1; }; git -C "$T/w" "$@" >/dev/null 2>&1; }
commit() { echo "$2" >>"$T/w/$1"; g add "$1"; g commit -qm "$3"; }

# scen: fresh origin + clone; main has a.txt b.txt; PR branch changes a.txt
# (head H, approved); main then moves (b.txt).
scen() {
  rm -rf "$T/o.git" "$T/w" "$T/rv"; mkdir -p "$T/rv"
  git init -q --bare -b main "$T/o.git"
  git clone -q "$T/o.git" "$T/w" 2>/dev/null
  g checkout -q -b main
  printf 'a\n' >"$T/w/a.txt"; printf 'b\n' >"$T/w/b.txt"; g add .; g commit -qm base; g push -q origin main
  g checkout -q -b pr; commit a.txt "pr change" pr1
  H=$(git -C "$T/w" rev-parse HEAD)
  g push -q origin "pr:refs/pull/7/head"
  printf 'manager-ok #7 %s\n' "$H" >"$T/rv/pr-7-${H:0:12}.ok"; chmod 600 "$T/rv/pr-7-${H:0:12}.ok"
  g checkout -q main; commit b.txt "main moves" m1; g push -q origin main
  g checkout -q pr
  echo '{"comments":[]}' >"$T/comments.json"
}
newhead() { git -C "$T/w" rev-parse HEAD >"$T/head"; g push -q -f origin "HEAD:refs/pull/7/head"; H2=$(cat "$T/head"); }
run() { out=$("$OC" "$@" 2>&1); rc=$?; }
carried() { [ -f "$T/rv/pr-7-${H2:0:12}.ok" ]; }

scen; g merge -q --no-edit origin/main; newhead
run --dry-run 7
t "dry run: says would carry, writes nothing" '[ $rc = 0 ] && grep -q "would carry" <<<"$out" && ! carried'
run 7
t "pure main merge: carried" '[ $rc = 0 ] && carried && grep -q "^carried-from $H\$" "$T/rv/pr-7-${H2:0:12}.ok"'
t "carried file: first line like approve-pr, mode 0600" '[ "$(head -1 "$T/rv/pr-7-${H2:0:12}.ok")" = "manager-ok #7 $H2" ] && [ "$(stat -c %a "$T/rv/pr-7-${H2:0:12}.ok")" = 600 ]'
run 7
t "run again: already approved" '[ $rc = 0 ] && grep -q "already approved" <<<"$out"'
# a second pure update chains from the carried file
g checkout -q main; commit b.txt "main moves again" m2; g push -q origin main; g checkout -q pr
g merge -q --no-edit origin/main; newhead; run 7
t "second main merge chains from the carried OK" '[ $rc = 0 ] && carried'

scen; g merge -q --no-edit origin/main; commit a.txt "more" extra; newhead; run 7
t "extra commit after the merge: refused" '[ $rc = 1 ] && ! carried && grep -q "not a merge of main" <<<"$out"'

scen; g merge -q --no-commit origin/main; echo evil >>"$T/w/a.txt"; g add a.txt; g commit -qm evilmerge; newhead; run 7
t "merge that changes the PR patch: refused" '[ $rc = 1 ] && ! carried && grep -q "own patch changed" <<<"$out"'

scen; g rebase -q origin/main 2>/dev/null; newhead; run 7
t "rebase (old head not an ancestor): refused" '[ $rc = 1 ] && ! carried && grep -q "not an ancestor" <<<"$out"'

scen; g merge -q --no-edit origin/main; newhead
echo '{"comments":[{"body":"x <!-- manager: changes -->","createdAt":"2099-01-01T00:00:00Z"}]}' >"$T/comments.json"; run 7
t "send-back newer than the OK: refused" '[ $rc = 1 ] && ! carried && grep -q "send-back" <<<"$out"'
echo '{"comments":[{"body":"x <!-- manager: changes -->","createdAt":"2000-01-01T00:00:00Z"}]}' >"$T/comments.json"; run 7
t "send-back older than the OK: carried" '[ $rc = 0 ] && carried'

scen; g merge -q --no-edit origin/main; newhead; rm -f "$T"/rv/*
run 7
t "no earlier OK: nothing" '[ $rc = 1 ] && ! carried && grep -q "no earlier OK" <<<"$out"'
scen; g merge -q --no-edit origin/main; newhead; chmod 666 "$T/rv/pr-7-${H:0:12}.ok"
run 7
t "earlier OK file writable by others: not valid, nothing" '[ $rc = 1 ] && ! carried'
run
t "usage" '[ $rc = 4 ]'
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
