#!/bin/bash
# Tests for the evidence gate (#1607, B10a): tools/claim_gate.py,
# tools/claim-gate, tools/keep-output. Fake gh, temp state dir.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
export STATE_DIR=$T/state; mkdir -p "$STATE_DIR"
# no check-claims here: the hook point is tested separately
export CLAIM_GATE_HOOK=$T/no-such-hook
printf '#!/bin/bash\n[ "$2" = repos/o/r/issues/5 ] && exit 0\nexit 1\n' >"$T/gh"; chmod +x "$T/gh"
export GH=$T/gh
# #1661: a PR the issues API does not know, but `gh pr view` does
printf '#!/bin/bash\n[ "$1" = pr ] && [ "$2" = view ] && [ "$3" = 9 ] && exit 0\nexit 1\n' >"$T/gh2"; chmod +x "$T/gh2"
G=$ROOT/tools/claim-gate
gate() { printf '%s\n' "$2" | "$G" "$1" 2>&1; }
SHA=$(git -C "$ROOT" rev-parse HEAD)
K=$("$ROOT/tools/keep-output" echo hi 2>/dev/null)

out=$(GH=$T/gh2 gate t "Fixed.
Evidence: o/r#9")
check "OWNER/REPO#N PR found by gh pr view: allowed" "[ \$? -eq 0 ]"
out=$(GH=$T/gh2 gate t "Fixed.
Evidence: o/r#10")
check "OWNER/REPO#N unknown to both: refused" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'not found on GitHub'"
out=$(gate t "Plain note, no result.")
check "no claim: allowed" "[ \$? -eq 0 ]"
out=$(gate t "The bug is fixed.")
check "uncited claim refused" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'no .Evidence'"
out=$(gate t "Fixed.
Evidence: deadbeef1")
check "dead sha refused, names it" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'deadbeef1: no such commit'"
out=$(gate t "Fixed.
Evidence: tools/nope.py:3")
check "missing file refused" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'file not found'"
out=$(gate t "Fixed.
Evidence: tools/secretary:999999")
check "line past end refused" "[ \$? -eq 2 ]"
out=$(gate t "Fixed.
Evidence: o/r#6")
check "missing issue refused" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'not found on GitHub'"
out=$(gate t "Fixed.
Evidence: /etc/passwd")
check "arbitrary file refused" "[ \$? -eq 2 ]"
out=$(gate t "Fixed.
Evidence:")
check "empty evidence refused" "[ \$? -eq 2 ]"
out=$(gate t "Fixed, it passes (12 tests).
Evidence:
- $SHA
- tools/secretary:1
- o/r#5
- https://code.claude.com/docs
- $K")
check "good reply allowed" "[ \$? -eq 0 ]"
out=$(gate t "Fixed.
Sources: o/r#5")
check "Sources: accepted" "[ \$? -eq 0 ]"
out=$(gate t "Say it <!-- ask: ok|problem -->")
check "ask marker is not a claim" "[ \$? -eq 0 ]"

# every trigger word needs evidence
bad=0
while IFS="|" read -r kind txt; do
  case $kind in '#'*|'') continue;; esac
  gate t "$txt" >/dev/null; [ $? -eq 2 ] || { bad=1; echo "not caught: $txt"; }
done <"$ROOT/tests/fixtures/claim-gate-triggers.txt"
out=$bad; check "every trigger fixture is refused" "[ $bad -eq 0 ]"

# keep-output
out=$(cat "$K"); check "keep-output saves cmd and output" "echo \"\$out\" | grep -q '^\$ echo hi' && echo \"\$out\" | grep -q '^hi'"
"$ROOT/tools/keep-output" false >/dev/null 2>&1
check "keep-output passes the exit code" "[ \$? -eq 1 ]"

# break-glass
now=$(date +%s)
printf 'reason: %s\nexpires: %s\n' 'test' $((now+600)) >"$STATE_DIR/break-glass-pipeline"
out=$(gate bg "The bug is fixed.")
check "flag allows" "[ \$? -eq 0 ]"
check "flag use is logged" "grep -q 'break-glass used: claim_gate | reason: test' $STATE_DIR/break-glass.log"
printf 'reason: %s\nexpires: %s\n' 'test' $((now-5)) >"$STATE_DIR/break-glass-pipeline"
out=$(gate bg "The bug is fixed.")
check "expired flag refused" "[ \$? -eq 2 ]"
printf 'reason: %s\nexpires: %s\n' '' $((now+600)) >"$STATE_DIR/break-glass-pipeline"
out=$(gate bg "The bug is fixed.")
check "flag without reason refused" "[ \$? -eq 2 ]"
printf 'reason: %s\nexpires: %s\n' 'x' $((now+999999)) >"$STATE_DIR/break-glass-pipeline"
out=$(gate bg "The bug is fixed.")
check "flag too far ahead refused" "[ \$? -eq 2 ]"
rm "$STATE_DIR/break-glass-pipeline"

# B10b hook point
printf '#!/bin/bash\ngrep -q BLOCKME "$1" && { echo no; exit 1; }\nexit 0\n' >"$T/hook"; chmod +x "$T/hook"
export CLAIM_GATE_HOOK=$T/hook
out=$(gate t "Fixed BLOCKME.
Evidence: o/r#5")
check "hook refusal refuses" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'check-claims refused'"
out=$(gate t "Fixed.
Evidence: o/r#5")
check "hook ok allows" "[ \$? -eq 0 ]"
export CLAIM_GATE_HOOK=$T/no-such-hook

# exempt machine voice
out=$(gate "secretary say --as router" "PR merged, 3 tests passed")
check "exempt poster allowed" "[ \$? -eq 0 ]"

# posters list: every poster is listed and goes through the gate
L=$ROOT/tests/claim-gate-posters.txt
bad=""
while IFS='|' read -r f kind note; do
  case $f in '#'*|'') continue;; esac
  [ -f "$ROOT/$f" ] || bad="$bad missing:$f"
  case $kind in
    gated) grep -q 'claim_gate' "$ROOT/$f" || bad="$bad ungated:$f";;
    via-secretary) grep -qE 'secretary|SEC\b' "$ROOT/$f" || bad="$bad nosec:$f";;
    exempt) [ -n "$note" ] || bad="$bad noreason:$f";;
    mention) ;;
    *) bad="$bad kind:$f";;
  esac
done <"$L"
out=$bad; check "listed posters are gated or exempt with reason" "[ -z '$bad' ]"
# #1850: poster discovery over DIR (default tools/ and modules/): raw gh
# posts, and callers of secretary say ("say" as an argument, or a
# "secretary say" call line). Prints files the list L does not name.
unlisted() {
  (cd "$1" && grep -rlIE '(gh|GH\}?)[" ,]+(issue|pr)[" ,]+(comment|create|review)|"(issue|pr)", "(comment|create|review)"|-X", "POST"|"say"|(\$\{?(SEC|SECRETARY|SAY|say)[A-Z_]*\}?|/secretary|\bsecretary) +(say|done) [-"$'"'"'#]' tools modules --exclude-dir=tests --exclude-dir=.wt --exclude=*.md --exclude=*.conf --exclude=*.json 2>/dev/null) |
  while read -r f; do grep -q "^$f|" "$L" || echo "$f"; done
}
miss=$(unlisted "$ROOT" | tr '\n' ' ')
out=$miss; check "no unlisted poster in tools/ or modules/" "[ -z '$miss' ]"
# the scan itself: an unlisted modules/ poster is found, a listed one is not
mkdir -p "$T/fake/modules/x" "$T/fake/tools"
printf 'run([SEC, "say", ref, text])\n' >"$T/fake/modules/x/poster.py"
out=$(unlisted "$T/fake")
check "scan finds an unlisted modules/ secretary-say poster" "[ \"\$out\" = modules/x/poster.py ]"
printf 'modules/x/poster.py|exempt|test\n' >"$T/L2"; out=$(L=$T/L2 unlisted "$T/fake")
check "scan: a listed poster is not reported" "[ -z \"\$out\" ]"
# #1850: the watchdog's real voice passes the real gate_poster + gate
sp=$(sed -n 's/^SPEAKER = "\([^"]*\)".*/\1/p' "$ROOT/modules/claude/office-watchdog/check-office.py")
poster=$(python3 -I -c 'import re,sys;s=open(sys.argv[1]).read();exec(re.search(r"def gate_poster.*?\n\n\n",s,re.S).group(0));print(gate_poster("say",sys.argv[2]))' "$ROOT/tools/secretary" "$sp")
out=$(gate "$poster" "Office watchdog: worker:claude2 stuck 201 min")
check "#1850 watchdog escalation text (voice '$sp') passes the gate" "[ \$? -eq 0 ]"
# secretary say/done really call the gate
out=$(grep -c 'claim_gate.require' "$ROOT/tools/secretary")
check "secretary gates say and done" "[ $out -ge 2 ]"
grep -q 'claim_gate.require' "$ROOT/tools/approve-pr"; check "approve-pr gated" "[ \$? -eq 0 ]"
# #1646: board post_test_steps text (steps from a real PR body + the
# fixed "Tap ok if it works" ask) is instructions, not a claim
out=$(gate "secretary say" "How to test #1634:
1. Open the app, Board tab.
2. Expected: the card shows the new line, the merged PR is listed.

Tap ok if it works, problem if not. <!-- ask: ok|problem -->")
check "#1646 test steps pass the gate" "[ \$? -eq 0 ]"
out=$(gate t "## How to test
1. Tap it, it works.
## Result
The bug is fixed.")
check "#1646 a claim after the steps is still refused" "[ \$? -eq 2 ]"
# #3166: route-done refuses absolute paths (the router cannot open them)
out=$(gate route-done "Card 1 is already on main.
Evidence: $K")
check "#3166 route-done: kept file refused with the reason" "[ \$? -eq 2 ] && echo \"\$out\" | grep -q 'route-done: the router runs as another user'"
out=$(gate route-done "Card 1 is already on main.
Evidence: $ROOT/tools/secretary:1")
check "#3166 route-done: absolute path:line refused" "[ \$? -eq 2 ]"
out=$(gate route-done "Card 1 is already on main.
Evidence: tools/secretary:1")
check "#3166 route-done: repo-relative path:line allowed" "[ \$? -eq 0 ]"
out=$(gate t "Card 1 is already on main.
Evidence: $K")
check "#3166 other poster: kept file still allowed" "[ \$? -eq 0 ]"
# #3564: gate_poster keeps a named voice (not the manager)
gp() { python3 -I -c 'import re,sys;s=open(sys.argv[1]).read();exec(re.search(r"def gate_poster.*?\n\n\n",s,re.S).group(0));print(gate_poster(sys.argv[2],sys.argv[3] or None))' "$ROOT/tools/secretary" "$1" "$2"; }
out=$(gp say "L4 planner")
check "#3564 gate_poster: named voice kept" "[ \"\$out\" = 'secretary say --as L4 planner' ]"
out=$(gp say "")
check "#3564 gate_poster: no voice is plain say" "[ \"\$out\" = 'secretary say' ]"
echo "pass=$pass fail=$fail"; [ $fail -eq 0 ]
