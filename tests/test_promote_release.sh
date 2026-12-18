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
printf '#!/bin/bash\necho deployed "$@" > %s/dep\n' "$T" > "$T/dep.sh"; chmod +x "$T/dep.sh"
sha() { git -C "$R" rev-parse "$1^{commit}"; }
# aft TAG [SEEN [COMMIT [extra]]]: the tap handler, with the card's args
aft() { pr "$1" --after-tap "--commit=${3:-$(sha "$1")}" "--seen-prod=${2:-${PRODSEEN:-none}}" ${4:+"$4"}; }
# go TAG [--rollback]: apply, then the tap with what the card recorded
go() { local seen; seen=$(prod); pr "$@" --apply >/dev/null || return 1; DEP=$T/dep.sh aft "$1" "${seen:-none}" "$(sha "$1")" "${2:-}" >/dev/null; }
echo a > "$R/f"; git -C "$R" add -A; git -C "$R" commit -q -m first
rel v1.0.0 no; rel v1.1.0 safe; rel v1.2.0-rc1 safe; rel v1.3.0 safe fail
git -C "$R" push -q origin main

out=$(pr v1.0.0); [ $? -eq 0 ] && echo "$out" | grep -q 'dry run' && [ -z "$(prod)" ] && [ ! -e "$BOARD_LOG" ] && ok "dry run changes nothing" || no "dry run: $out"
out=$(pr v1.0.0 --apply); [ $? -eq 0 ] && [ -z "$(prod)" ] && grep -q 'add Pending approval' "$BOARD_LOG" && grep -q "after-tap --commit=$(sha v1.0.0) --seen-prod=none" "$BOARD_LOG" && ok "apply does not push: prod unchanged, tap card filed with commit and seen prod" || no "apply: $out"
rm -f "$T/dep"; go v1.0.0; [ "$(prod)" = "$(sha v1.0.0)" ] && [ "$(cat "$T/dep")" = "deployed v1.0.0" ] && ok "first promote: tap pushes prod, then deploys" || no "first promote"
go v1.1.0; [ "$(prod)" = "$(sha v1.1.0)" ] && ok "fast-forward ok" || no "ff"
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
rel v1.5.0 safe; go v1.5.0
out=$(pr v1.1.0 --apply --rollback); [ $? -eq 0 ] && [ "$(prod)" = "$(sha v1.5.0)" ] && grep -q -- '--seen-prod=.* --rollback' "$BOARD_LOG" && ok "rollback apply files the card, prod unchanged" || no "rb apply: $out"
go v1.1.0 --rollback; [ "$(prod)" = "$(sha v1.1.0)" ] && ok "rollback to 'rollback: safe' ok, forced only after the tap" || no "rb safe"
# --after-tap refusals
rel v1.6.0 safe; cur=$(prod); PRODSEEN=$cur
out=$(aft v1.6.0 "$cur" "" ); [ $? -eq 2 ] && echo "$out" | grep -q 'deploy-prod not installed' && [ "$(prod)" = "$cur" ] && ok "after-tap without deploy-prod: exit 2, no push" || no "after-tap missing: $out"
before=$(prod)
out=$(DEP=$T/dep.sh aft v1.6.0 "$(sha v1.0.0)"); [ $? -eq 1 ] && echo "$out" | grep -q 'prod moved' && [ "$(prod)" = "$before" ] && ok "after-tap refuses when prod moved" || no "prod moved: $out"
out=$(DEP=$T/dep.sh aft v1.6.0 "$before" "$(sha v1.1.0)"); [ $? -eq 1 ] && echo "$out" | grep -q 'tag v1.6.0 moved' && [ "$(prod)" = "$before" ] && ok "after-tap refuses when the tag moved" || no "tag moved: $out"
out=$(DEP=$T/dep.sh aft v1.6.0 "$before" "" ); [ $? -eq 0 ] && [ "$(prod)" = "$(sha v1.6.0)" ] && ok "after-tap with matching card pushes" || no "after-tap ok: $out"
out=$(pr v1.6.0 --after-tap); [ $? -eq 1 ] && echo "$out" | grep -q 'needs --commit' && ok "after-tap without card args refused" || no "no args: $out"
rel v1.7.0 safe; sed -i 's/pass/fail/' "$R/wiki/releases/v1.7.0-audit.md"; before=$(prod)
out=$(DEP=$T/dep.sh aft v1.7.0 "$before"); [ $? -eq 1 ] && echo "$out" | grep -q 'fail row' && [ "$(prod)" = "$before" ] && ok "after-tap re-checks the audit" || no "audit after-tap: $out"
exit $fail
