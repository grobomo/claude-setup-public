#!/bin/bash
# Tests for tools/accept-merged-decisions (#765) and the health check
# check-decisions-accepted.sh. Fake gh for PR mode; a temp git repo
# for --local; fixture dirs for --check.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
A=${ACCEPT:-$D/tools/accept-merged-decisions}
C=$D/modules/monitoring/health-checks/checks/check-decisions-accepted.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }

# Fixtures: wrapped Status (like 0079), one-line, user-waiting, done.
mkdir -p "$T/dec"
printf '# 0091: a\n\nStatus: proposed 2026-12-16 (claude3, card #1; manager accepts on\nmerge, the user taps). Narrows 0040.\n\n## Context\nmanager accepts on merge\n' >"$T/dec/0091-a.md"
printf '# 0092: b\n\nStatus: proposed 2026-12-14 (claude2, card #2; manager accepts on merge)\n' >"$T/dec/0092-b.md"
printf '# 0093: c\n\nStatus: proposed (needs the user'"'"'s yes on #3)\n\nmanager accepts on merge\n' >"$T/dec/0093-c.md"
printf '# 0094: d\n\nStatus: accepted 2026-12-10 (manager)\n' >"$T/dec/0094-d.md"
cp -r "$T/dec" "$T/orig"

# --check re-reads each hit on the remote's main (#771). Fake gh: the
# remote copy of NAME is $T/remote/NAME; a missing one = API error.
mkdir -p "$T/cbin" "$T/remote"
cat >"$T/cbin/gh" <<GH
#!/bin/bash
echo "\$*" >>"$T/cgh.log"
pwd >>"$T/cpwd.log"
f="$T/remote/\$(basename "\${2%%?ref=*}")"
[ -f "\$f" ] || { echo "HTTP 502 bad gateway" >&2; exit 1; }
echo "{\"sha\":\"s\",\"content\":\"\$(base64 -w0 <"\$f")\"}"
GH
chmod +x "$T/cbin/gh"
export GH=$T/cbin/gh
cp "$T/dec"/0091-a.md "$T/dec"/0092-b.md "$T/remote/"

# --check
out=$("$A" --check "$T/dec"); rc=$?
t "check: rc 1 with open records" '[ $rc = 1 ]'
t "check: names exactly 0091 and 0092" 'grep -q "still proposed: 0091, 0092;" <<<"$out"'
t "check: proposed on both -> --local advice" 'grep -q "run tools/accept-merged-decisions --local" <<<"$out"'
t "check: asked the remote for each hit" 'grep -q "repos/{owner}/{repo}/contents/wiki/decisions/0091-a.md?ref=main" "$T/cgh.log"'
# gh needs a git cwd to fill {owner}/{repo}: --check run from / must
# still call gh inside the decisions folder
(cd / && "$A" --check "$T/dec" >/dev/null)
t "check: gh ran inside the folder, not the caller cwd" '[ -s "$T/cpwd.log" ] && ! grep -qvx "$(cd "$T/dec" && pwd -P)" "$T/cpwd.log"'
# (a) accepted on the remote, tree not pulled
printf '# 0091: a\n\nStatus: accepted 2026-12-16 (manager, on merge of PR 9); was proposed\n' >"$T/remote/0091-a.md"
printf '# 0092: b\n\nStatus: accepted 2026-12-16 (manager, on merge of PR 9); was proposed\n' >"$T/remote/0092-b.md"
out=$("$A" --check "$T/dec"); rc=$?
t "check (a): remote accepted -> rc 0" '[ $rc = 0 ]'
t "check (a): says not pulled yet" 'grep -q "^0091: accepted on {owner}/{repo} main; this tree is not pulled yet" <<<"$out"'
t "check (a): no --local advice" '! grep -q -- "--local" <<<"$out"'
out=$(DECISIONS_DIR=$T/dec sh "$C"); rc=$?
t "health check (a): passes on an unpulled tree" '[ $rc = 0 ]'
# mixed: 0091 flipped remotely, 0092 still proposed there
cp "$T/dec/0092-b.md" "$T/remote/0092-b.md"
out=$("$A" --check "$T/dec"); rc=$?
t "check mixed: only 0092 is a hit" '[ $rc = 1 ] && grep -q "still proposed: 0092;" <<<"$out" && grep -q "^0091: accepted on" <<<"$out"'
# (c) API fails
rm -f "$T/remote/0091-a.md"
out=$("$A" --check "$T/dec"); rc=$?
t "check (c): API error -> rc 1, reason, hit kept" '[ $rc = 1 ] && grep -q "^0091: cannot read remote: .*502" <<<"$out" && grep -q "still proposed: 0091, 0092;" <<<"$out"'
cp "$T/dec"/0091-a.md "$T/dec"/0092-b.md "$T/remote/"
out=$(DECISIONS_DIR=$T/dec sh "$C"); rc=$?
t "health check: fails on the same records" '[ $rc = 1 ] && grep -q "0091, 0092" <<<"$out"'
out=$(DECISIONS_DIR=$T/empty-none sh "$C"); rc=$?
t "health check: empty dir passes" '[ $rc = 0 ]'

# --local in a temp git repo: 0091 added by a squash "(#77)" commit,
# 0093 too (user-waiting), 0095 added without a PR number.
G=$T/repo
mkdir -p "$G/wiki/decisions"
git -C "$G" init -q
cp "$T/dec/0091-a.md" "$T/dec/0093-c.md" "$G/wiki/decisions/"
git -C "$G" add -A
GIT_COMMITTER_DATE=2026-12-15T10:00:00 git -C "$G" -c user.name=t -c user.email=t@example.invalid commit -q -m "#1 Thing (#77)"
cp "$T/dec/0092-b.md" "$G/wiki/decisions/0095-e.md"
git -C "$G" add -A
git -C "$G" -c user.name=t -c user.email=t@example.invalid commit -q -m "local work"
out=$(cd "$G" && "$A" --local wiki/decisions/0091-a.md wiki/decisions/0093-c.md); rc=$?
t "local: rc 0" '[ $rc = 0 ]'
t "local: 0091 flipped with PR and merge date" 'grep -qx "Status: accepted 2026-12-15 (manager, on merge of PR 77); was proposed 2026-12-16 (claude3, card #1; manager accepts on" "$G/wiki/decisions/0091-a.md"'
t "local: rest of the record unchanged" 'diff <(sed 1,3d "$T/dec/0091-a.md") <(sed 1,3d "$G/wiki/decisions/0091-a.md") >/dev/null'
t "local: user-waiting 0093 untouched" 'cmp -s "$T/dec/0093-c.md" "$G/wiki/decisions/0093-c.md"'
out=$(cd "$G" && "$A" --local wiki/decisions/0095-e.md); rc=$?
t "local: no (#N) commit -> rc 1, untouched" '[ $rc = 1 ] && cmp -s "$T/dec/0092-b.md" "$G/wiki/decisions/0095-e.md"'
out=$(cd "$G" && "$A" --local wiki/decisions/0091-a.md); rc=$?
t "local: second run is a no-op" '[ $rc = 0 ] && grep -q "not eligible" <<<"$out"'
t "check after flip: only 0095 left" 'grep -q "still proposed: 0095;" <<<"$("$A" --check "$G/wiki/decisions")"'

# PR mode with a fake gh. PR 5 adds 0091 (eligible), 0093 (not),
# a tool file and a lesson. PR 6: the PUT fails. PR 7: list fails.
mkdir -p "$T/bin"
cat >"$T/bin/gh" <<GH
#!/bin/bash
echo "\$*" >>"$T/gh.log"
b64() { base64 -w0 <"\$1"; }
case "\$*" in
  *"pulls/7/files"*) exit 1 ;;
  *"pulls/"*"/files"*) printf 'wiki/decisions/0091-a.md\nwiki/decisions/0093-c.md\ntools/x\nwiki/lessons/5-x.md\n' ;;
  "api repos/o/r/contents/wiki/decisions/0091-a.md?ref=main")
    echo "{\"sha\":\"s91\",\"content\":\"\$(b64 "$T/orig/0091-a.md")\"}" ;;
  "api repos/o/r/contents/wiki/decisions/0093-c.md?ref=main")
    echo "{\"sha\":\"s93\",\"content\":\"\$(b64 "$T/orig/0093-c.md")\"}" ;;
  "api -X PUT "*)
    cat >"$T/put.json"
    [ "\$(cat "$T/putrc" 2>/dev/null)" = 1 ] && { echo "409 sha"; exit 1; }
    echo '{}' ;;
  *) exit 1 ;;
esac
GH
chmod +x "$T/bin/gh"
export GH=$T/bin/gh ACCEPT_DATE=2026-12-17
out=$("$A" 5 -R o/r); rc=$?
t "pr: rc 0" '[ $rc = 0 ]'
t "pr: asks for ADDED files only" 'grep -q "select(.status == \"added\")" "$T/gh.log"'
t "pr: one PUT (0091 only)" '[ "$(grep -c "^api -X PUT" "$T/gh.log")" = 1 ] && grep -q "PUT repos/o/r/contents/wiki/decisions/0091-a.md" "$T/gh.log"'
t "pr: PUT pins sha and branch main" 'python3 -I -c "import json,sys;d=json.load(open(sys.argv[1]));sys.exit(0 if d[\"sha\"]==\"s91\" and d[\"branch\"]==\"main\" else 1)" "$T/put.json"'
t "pr: new content is the flip" 'python3 -I -c "import json,sys,base64;d=json.load(open(sys.argv[1]));t=base64.b64decode(d[\"content\"]).decode();sys.exit(0 if \"Status: accepted 2026-12-17 (manager, on merge of PR 5); was proposed 2026-12-16\" in t else 1)" "$T/put.json"'
t "pr: 0093 left alone, said so" 'grep -q "0093-c.md: not" <<<"$out"'
t "pr: non-decision files never read" '! grep -q "contents/tools\|contents/wiki/lessons" "$T/gh.log"'
rm -f "$T/gh.log"; echo 1 >"$T/putrc"
out=$("$A" 6 -R o/r); rc=$?
t "pr: PUT fails -> rc 1, says failed" '[ $rc = 1 ] && grep -q "commit failed" <<<"$out"'
rm -f "$T/putrc"
out=$("$A" 7 -R o/r); rc=$?
t "pr: file list fails -> rc 1" '[ $rc = 1 ] && grep -q "cannot list" <<<"$out"'
out=$("$A" 2>&1); rc=$?
t "usage: rc 2" '[ $rc = 2 ]'
out=$("$A" 5 -X o/r 2>&1); rc=$?
t "usage: bad flag rc 2" '[ $rc = 2 ]'

# No --check on this repo's tree here: a PR that adds a new "accepts
# on merge" record must pass. Main is checked by the health check.
echo "fail=$fail"
[ "$fail" = 0 ]
