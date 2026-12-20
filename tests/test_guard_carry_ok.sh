#!/bin/bash
# #1334: guard check() carries a "Manager: OK" from an older commit O
# to head H when the PR's own diff has the same tree (carry-pr-ok rules, #1543). Real git in a
# temp repo (origin + clone), stub gh. Cases: carried; H adds a line (own commit);
# send-back after the OK; O not fetchable; exact OK needs no git.
# shellcheck disable=SC2034,SC2016
export MANAGER_LOGIN=boss BOARD_CONFIG=/nonexistent  # #1545
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
P=0; F=0
ok() { P=$((P+1)); echo "ok   $1"; }
no() { F=$((F+1)); echo "FAIL $1"; }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
G() { git -C "$T/w" -c user.name=t -c user.email=t@x "$@"; }
git init -q --bare "$T/o.git"
git clone -q "$T/o.git" "$T/w" 2>/dev/null
cd "$T/w" && G checkout -q -b main
seq 1 30 >a.txt; seq 1 5 >b.txt; mkdir -p tools; echo x >tools/check-protected-paths
G add -A; G commit -qm base; G push -q origin main
G checkout -q -b pr; echo new >c.txt; G add -A; G commit -qm pr
O=$(G rev-parse HEAD); G push -q origin pr
G checkout -q main; echo m >>b.txt; G add -A; G commit -qm mainmove; G push -q origin main
G checkout -q pr; G merge -q --no-edit main; H=$(G rev-parse HEAD); G push -q origin pr
echo more >>c.txt; G commit -qam more; H2=$(G rev-parse HEAD)
G push -q origin pr
G checkout -q -b reindent "$H"; sed -i "s/^new/ new/" c.txt; G commit -qam reindent; H3=$(G rev-parse HEAD); G push -q origin reindent
G checkout -q -b edited "$O"; G merge -q --no-commit --no-ff main; echo edit >>c.txt; G add -A; G commit -qm "merge with edit"; H4=$(G rev-parse HEAD); G push -q origin edited
mkdir -p "$T/bin"
cat >"$T/bin/gh" <<GH
#!/bin/bash
case "\$*" in
  "pr view"*) echo "{\"number\":7,\"headRefOid\":\"\$HEADSHA\",\"url\":\"https://github.com/o/r/pull/7\"}" ;;
  *"/files") echo '[[{"filename":"tools/hand-merge-pr"}]]' ;;
  *"/reviews") echo "[[{\"commit_id\":\"\$OKSHA\",\"user\":{\"login\":\"boss\"},\"body\":\"Manager: OK\",\"submitted_at\":\"2026-12-18T10:00:00Z\"}]]" ;;
  *"/comments") echo "\$COMMENTS" ;;
esac
GH
chmod +x "$T/bin/gh"
cat >"$T/run.py" <<'PY'
import importlib.util, sys, time
s = importlib.util.spec_from_file_location("g", sys.argv[1])
g = importlib.util.module_from_spec(s); s.loader.exec_module(g)
g._deadline[0] = time.monotonic() + 40
try:
    print(g.check("7", None, sys.argv[2]))
except g.Deny as e:
    print("DENY", e); sys.exit(1)
PY
run() { out=$(PATH=$T/bin:$PATH HEADSHA=$1 OKSHA=$2 COMMENTS="${3:-[[]]}" python3 -I "$T/run.py" "$D/modules/claude/continuous-work/guard-protected-merge.py" "$T/w" 2>&1); rc=$?; }
run "$H" "$O"
t "carried: allowed, log names O" '[ $rc = 0 ] && grep -q "protected OK carried from ${O:0:7} (clean main-merge)" <<<"$out" && grep -q "True" <<<"$out"'
run "$H2" "$O"
t "H adds a line: refused" '[ $rc = 1 ] && grep -q DENY <<<"$out"'
run "$H3" "$O"
t "H re-indents a line: refused" '[ $rc = 1 ] && grep -q DENY <<<"$out"'
run "$H4" "$O"
t "main-merge with an edit (tree differs): refused" '[ $rc = 1 ] && grep -q DENY <<<"$out"'
run "$H" "$O" '[[{"body":"<!-- manager: changes -->","created_at":"2026-12-18T11:00:00Z"}]]'
t "send-back after the OK: refused" '[ $rc = 1 ] && grep -q "sent back" <<<"$out"'
run "$H" "$O" '[[{"body":"<!-- manager: changes -->","created_at":"2026-12-18T09:00:00Z"}]]'
t "send-back before the OK: allowed" '[ $rc = 0 ]'
run "$H" "$(printf 'a%.0s' $(seq 40))"
t "O not fetchable: refused" '[ $rc = 1 ] && grep -q DENY <<<"$out"'
run "$H" "$H"
t "exact OK: allowed, nothing carried" '[ $rc = 0 ] && ! grep -q carried <<<"$out"'
echo "$P passed, $F failed"; [ $F = 0 ]
