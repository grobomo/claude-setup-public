#!/bin/bash
# Tests for tools/steps-to-pending (#1099): a merged PR that adds
# wiki/queue/N.steps moves open card N to Pending approval. Fake gh and
# board; --scan runs in a temp git repo standing in for origin/main.
# shellcheck disable=SC2016
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/tools" "$T/r/wiki/queue"
cp "$D/tools/steps-to-pending" "$T/tools/"
cat >"$T/bin/gh" <<EOF2
#!/bin/bash
echo "\$*" >>"$T/gh.log"
[ "\$1" = api ] && { cat "$T/files.json"; exit \${GH_RC:-0}; }
[ "\$1" = pr ] && { cat "$T/pv.json"; exit 0; }
exit 1
EOF2
cat >"$T/bin/board" <<EOF2
#!/bin/sh
echo "\$*" >>"$T/board.log"
[ "\$1" = cards-json ] && { cat "$T/cards.json"; exit 0; }
exit \${MOVE_RC:-0}
EOF2
chmod +x "$T/bin/"* "$T/tools/"*
# 123 open in Verify, 124 open already Pending approval, 125 closed, 126 open Queued
cat >"$T/cards.json" <<'J'
[{"number":123,"status":"Verify","state":"OPEN"},
 {"number":124,"status":"Pending approval","state":"OPEN"},
 {"number":125,"status":"Verify","state":"CLOSED"},
 {"number":126,"status":"Queued","state":"OPEN"}]
J
fail=0
run() { # name, expected rc, args...
  n=$1; want=$2; shift 2
  rm -f "$T/board.log" "$T/gh.log"
  out=$(GH="$T/bin/gh" BOARD="$T/bin/board" python3 -I "$T/tools/steps-to-pending" "$@" 2>&1); rc=$?
  if [ "$rc" = "$want" ]; then echo "ok   $n (rc $rc)"; else echo "FAIL $n: rc $rc want $want :: $out"; fail=1; fi
}
moved() { if grep -q -- "^move $2 Pending approval" "$T/board.log" 2>/dev/null; then echo "ok   $1"; else echo "FAIL $1 (no move $2)"; fail=1; fi; }
unmoved() { if grep -q -- "^move " "$T/board.log" 2>/dev/null; then echo "FAIL $1: $(grep '^move' "$T/board.log")"; fail=1; else echo "ok   $1"; fi; }
file() { printf '[[{"filename":"%s","status":"%s"}]]' "$1" "${2:-added}" >"$T/files.json"; }

file wiki/queue/123.steps
run "pr with 123.steps" 0 --pr 7 -R o/p
moved "card 123 moved" 123
file wiki/queue/123.steps modified
run "pr changes 123.steps" 0 --pr 7 -R o/p
moved "changed steps: moved" 123
file wiki/other.md
run "pr without steps" 0 --pr 7 -R o/p
unmoved "no steps: no move"
file wiki/queue/125.steps
run "steps for a closed card" 0 --pr 7 -R o/p
unmoved "closed card: no move"
file wiki/queue/124.steps
run "card already Pending approval" 0 --pr 7 -R o/p
unmoved "already pending: no move"
file wiki/queue/999.steps
run "card not on the board" 0 --pr 7 -R o/p
unmoved "unknown card: no move"
file wiki/queue/123.steps removed
run "steps file removed" 0 --pr 7 -R o/p
unmoved "removed steps: no move"
# gh pr view (no -R) marks deletions as changeType DELETED (PR 888)
pv() { printf '{"files":[{"path":"%s","changeType":"%s"}]}' "$1" "$2" >"$T/pv.json"; }
pv wiki/queue/123.steps DELETED
run "pr view: steps deleted" 0 --pr 7
unmoved "pr view deleted: no move"
pv wiki/queue/123.steps ADDED
run "pr view: steps added" 0 --pr 7
moved "pr view added: moved" 123
file wiki/queue/sub/123.steps
run "other path" 0 --pr 7 -R o/p
unmoved "wiki/queue/sub: no move"
file wiki/queue/123.steps
run "dry run" 0 --pr 7 -R o/p --dry-run
unmoved "dry run: no move"
MOVE_RC=1 run "move fails" 2 --pr 7 -R o/p
GH_RC=1 run "gh fails" 1 --pr 7 -R o/p
run "usage" 4 --pr x

# --scan on a temp repo
git -C "$T/r" init -q -b main
git -C "$T/r" config user.email t@t; git -C "$T/r" config user.name t
touch "$T/r/wiki/queue/123.steps" "$T/r/wiki/queue/124.steps" "$T/r/wiki/queue/125.steps" "$T/r/wiki/queue/126.steps" "$T/r/wiki/queue/notes.md"
git -C "$T/r" add -A; git -C "$T/r" commit -qm x
mkdir -p "$T/r/tools"; cp "$T/tools/steps-to-pending" "$T/r/tools/"
RUN="$T/r/tools/steps-to-pending"
out=$(cd "$T/r" && GH="$T/bin/gh" BOARD="$T/bin/board" python3 -I "$RUN" --scan --ref main 2>&1)
case "$out" in *"#123: has wiki/queue/123.steps but is in [Verify]"*"#126"*) echo "ok   scan warns for 123 and 126";; *) echo "FAIL scan: $out"; fail=1;; esac
case "$out" in *124*|*125*) echo "FAIL scan names a pending/closed card: $out"; fail=1;; *) echo "ok   scan skips pending and closed";; esac
grep -q "^move" "$T/board.log" && { echo "FAIL scan moved without --fix"; fail=1; } || echo "ok   scan without --fix does not move"
GH="$T/bin/gh" BOARD="$T/bin/board" python3 -I "$RUN" --scan --fix --ref main >/dev/null 2>&1
moved "scan --fix moves 123" 123
moved "scan --fix moves 126" 126
echo "fail=$fail"
[ "$fail" = 0 ]
