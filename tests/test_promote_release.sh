#!/bin/bash
# shellcheck disable=SC2181,SC2015  # test style: ok/no after a chained check
# #1451: tests for tools/promote-release (phase 4 of #1293)
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
git init -q --bare -b main "$T/o.git"
R=$T/r; git init -q -b main "$R"; git -C "$R" remote add origin "$T/o.git"
cat >"$T/board" <<'EOB'
#!/bin/bash
echo "$@" >> "$BOARD_LOG"; [ "$1" = add ] && [ "$3" ] && cat "$5" >> "$BOARD_LOG"; echo "added #99"
EOB
chmod +x "$T/board"; export BOARD_LOG=$T/board.log
pr() { PROMOTE_REPO=$R PROMOTE_BOARD_CMD=$T/board PROMOTE_DEPLOY_CMD=${DEP:-$T/none} bash "$D/tools/promote-release" "$@"; }
prod() { git -C "$T/o.git" rev-parse -q --verify refs/heads/prod; }
rel() { # rel VERSION ROLLBACK [AUDITROW]: commit notes+audit, tag
  mkdir -p "$R/wiki/releases"; echo "rollback: $2" > "$R/wiki/releases/$1.md"
  printf '| n | s | t |\n| a | %s | x |\n' "${3:-pass}" > "$R/wiki/releases/$1-audit.md"
  git -C "$R" add -A; git -C "$R" commit -q -m "release $1"; git -C "$R" tag -a "$1" -m "$1"
}
echo a > "$R/f"; git -C "$R" add -A; git -C "$R" commit -q -m first
rel v1.0.0 no; rel v1.1.0 safe; rel v1.2.0-rc1 safe; rel v1.3.0 safe fail
git -C "$R" push -q origin main

out=$(pr v1.0.0); [ $? -eq 0 ] && echo "$out" | grep -q 'dry run' && [ -z "$(prod)" ] && [ ! -e "$BOARD_LOG" ] && ok "dry run changes nothing" || no "dry run: $out"
out=$(pr v1.0.0 --apply); [ $? -eq 0 ] && [ "$(prod)" = "$(git -C "$R" rev-parse 'v1.0.0^{commit}')" ] && grep -q 'add Pending approval' "$BOARD_LOG" && grep -q 'after-tap' "$BOARD_LOG" && ok "first promote pushes prod and files the tap card" || no "apply: $out"
out=$(pr v1.1.0 --apply); [ $? -eq 0 ] && [ "$(prod)" = "$(git -C "$R" rev-parse 'v1.1.0^{commit}')" ] && ok "fast-forward ok" || no "ff: $out"
out=$(pr v1.2.0-rc1 --apply); [ $? -eq 1 ] && echo "$out" | grep -q 'release candidate' && ok "rc tag refused" || no "rc: $out"
out=$(pr v1.3.0 --apply); [ $? -eq 1 ] && echo "$out" | grep -q 'fail row' && ok "audit fail refused" || no "audit: $out"
out=$(pr v9.9.9); [ $? -eq 1 ] && echo "$out" | grep -q 'does not exist' && ok "missing tag refused" || no "missing: $out"
before=$(prod)
out=$(pr v1.0.0 --apply); [ $? -eq 1 ] && echo "$out" | grep -q 'not a fast-forward' && [ "$(prod)" = "$before" ] && ok "older tag without --rollback refused" || no "behind: $out"
out=$(pr v1.0.0 --apply --rollback); [ $? -eq 1 ] && echo "$out" | grep -q "rollback: safe" && [ "$(prod)" = "$before" ] && ok "rollback to 'rollback: no' refused" || no "rb no: $out"
# diverged tag: a commit not descending from prod
git -C "$R" checkout -q -q -b side v1.0.0~1 2>/dev/null; echo z > "$R/z"; git -C "$R" add -A; git -C "$R" commit -q -m side
rel v1.4.0 safe; git -C "$R" checkout -q main; git -C "$R" show side:wiki/releases/v1.4.0-audit.md > "$R/wiki/releases/v1.4.0-audit.md"
out=$(pr v1.4.0 --apply); [ $? -eq 1 ] && echo "$out" | grep -q 'not a fast-forward' && [ "$(prod)" = "$before" ] && ok "non-ff refused" || no "non-ff: $out"
# rollback to a safe older tag: make v1.1.0 old, prod at v1.5.0
rel v1.5.0 safe; pr v1.5.0 --apply >/dev/null
out=$(pr v1.1.0 --apply --rollback); [ $? -eq 0 ] && [ "$(prod)" = "$(git -C "$R" rev-parse 'v1.1.0^{commit}')" ] && ok "rollback to 'rollback: safe' ok" || no "rb safe: $out"
# --after-tap
out=$(pr v1.1.0 --after-tap); [ $? -eq 2 ] && echo "$out" | grep -q 'deploy-prod not installed' && ok "after-tap without deploy-prod: exit 2" || no "after-tap missing: $out"
printf '#!/bin/bash\necho deployed "$@" > %s/dep\n' "$T" > "$T/dep.sh"; chmod +x "$T/dep.sh"
DEP=$T/dep.sh pr v1.1.0 --after-tap >/dev/null; [ "$(cat "$T/dep" 2>/dev/null)" = "deployed v1.1.0" ] && ok "after-tap runs the deploy cmd" || no "after-tap run"
out=$(DEP=$T/dep.sh pr v1.0.0 --after-tap); [ $? -eq 1 ] && ok "after-tap refused when prod is not at the tag" || no "after-tap stale: $out"
exit $fail
