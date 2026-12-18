#!/bin/bash
# #1299: tests for tools/run-deep-review (phase 5 of #1293)
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
R=$T/r; git init -q -b main "$R"
mkdir -p "$R/modules/alpha" "$R/modules/beta" "$R/tools" "$R/wiki"
for f in modules/alpha/a.sh modules/beta/b.sh tools/t.sh wiki/w.md; do echo x > "$R/$f"; done
git -C "$R" add -A; git -C "$R" commit -q -m "#1 base"
git -C "$R" tag -a v1.0.0-rc1 -m rc1; git -C "$R" tag -a v1.0.0 -m final
echo late > "$R/modules/alpha/late.sh"; git -C "$R" add -A; git -C "$R" commit -q -m "#2 after"
# fake reviewer: one finding per module, lists the files it saw
cat > "$T/rev" <<'EOS'
#!/bin/bash
cat >/dev/null
echo "noise line"
echo "FINDING: bug in $1 | $(ls "$2/$1" | tr '\n' ' ')"
EOS
cat > "$T/board" <<'EOS'
#!/bin/bash
echo "$*" >> "$BOARD_LOG"; [ "$4" = -F ] && cat "$5" >> "$BOARD_LOG"
n=$(grep -c "^add " "$BOARD_LOG"); echo "Parked: #$((900+n)) $2"
EOS
chmod +x "$T/rev" "$T/board"
export DEEP_REVIEW_REPO=$R DEEP_REVIEW_REVIEWER=$T/rev DEEP_REVIEW_BOARD=$T/board
export DEEP_REVIEW_STATE=$T/state DEEP_REVIEW_AUDIT=$T/audit.md BOARD_LOG=$T/log
run() { bash "$D/tools/run-deep-review" "$@"; }

out=$(run v1.0.0 --max 2); [ $? -eq 1 ] && echo "$out" | grep -q 'not an rc tag' && ok "final tag refused" || no "final tag refused"
out=$(run nope); [ $? -eq 1 ] && ok "unknown tag refused" || no "unknown tag refused"
out=$(run v1.0.0-rc1 --max 2 --dry-run)
echo "$out" | grep -q 'prompt: .*logic errors' && echo "$out" | grep -q 'card: .*module modules/alpha' && echo "$out" | grep -q 'card: .*module modules/beta' && ok "dry run lists prompt and cards for 2 modules" || no "dry run: $out"
[ ! -e "$T/state" ] && [ ! -e "$T/log" ] && [ -z "$(git -C "$R" status --porcelain)" ] && ok "dry run writes nothing" || no "dry run writes nothing"
out=$(run v1.0.0-rc1 --max 2)
[ "$(grep -c "^add Parked" "$T/log")" = 2 ] && grep -q '^add Parked \[review v1.0.0-rc1\] bug in modules/alpha' "$T/log" && ok "2 cards filed" || no "2 cards: $(cat "$T/log")"
grep -q 'a.sh' "$T/log" && ! grep -q 'late.sh' "$T/log" && ok "reviewer saw the tag, not later commits" || no "tag content"
A=$T/audit.md
grep -q 'modules/alpha: bug in modules/alpha' "$A" && ok "audit file written" || no "audit file"
grep -q 'modules/alpha: bug in modules/alpha (card #901)' "$A" && grep -q 'modules/beta: bug in modules/beta (card #902)' "$A" && ok "audit lines carry the card id" || no "card ids: $(cat "$A")"
[ "$(sort "$T/state" | tr '\n' ' ')" = "modules/alpha modules/beta " ] && ok "state has 2 done" || no "state: $(cat "$T/state")"
[ -z "$(git -C "$R" status --porcelain)" ] && echo "$out" | grep -q "audit file: $T/audit.md" && ok "override audit: repo clean, path printed" || no "repo not clean: $(git -C "$R" status --porcelain)"
out=$(run v1.0.0-rc1 --max 5)
[ "$(grep -c "^add Parked" "$T/log")" = 4 ] && echo "$out" | grep -q '0 not yet done' && ok "resume does only the rest (tools, wiki)" || no "resume: $out"
[ "$(grep -c 'bug in modules/alpha' "$T/log")" = 1 ] && ok "no module reviewed twice" || no "dup"
out=$(run v1.0.0-rc1); echo "$out" | grep -q 'reviewed 0 module' && [ "$(grep -c "^add Parked" "$T/log")" = 4 ] && ok "all done: nothing to do" || no "all done: $out"
# default audit path: wiki/releases/vX.Y.Z-audit.md in the repo (card #1343)
out=$(DEEP_REVIEW_AUDIT='' DEEP_REVIEW_STATE=$T/state2 run v1.0.0-rc1 --max 1)
D1=$R/wiki/releases/v1.0.0-audit.md
grep -q 'modules/alpha: bug in modules/alpha (card #' "$D1" && echo "$out" | grep -q "audit file: $D1" && ok "default audit file is wiki/releases/vX.Y.Z-audit.md" || no "default path: $out"
rm -f "$D1"
# failing reviewer: not marked done
printf '#!/bin/bash\nexit 3\n' > "$T/rev"; rm -f "$T/state"
out=$(run v1.0.0-rc1 --max 1); [ $? -eq 1 ] && [ ! -s "$T/state" ] && ok "reviewer failure: not marked done" || no "failure: $out"
exit $fail
