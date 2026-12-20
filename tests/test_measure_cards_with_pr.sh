#!/bin/bash
# Test tools/measure-cards-with-pr (#1726). Run: bash tests/test_measure_cards_with_pr.sh
T=$(dirname "$0")/../tools/measure-cards-with-pr
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
NOW=$(date -d '2026-12-20 12:00:00 UTC' +%s)
fail=0
chk() { if [ "$2" = "$3" ]; then echo "ok $1"; else echo "FAIL $1: want $2 got $3"; fail=1; fi; }
cat > "$D/gh" <<G
#!/bin/bash
[ -e "$D/gh.fail" ] && exit 1
cat "$D/gh.json"
G
chmod +x "$D/gh"; export FLOW_GH="$D/gh"
run() { "$T" --now "$NOW" --starts "$D/s.jsonl" "$@"; }
j() { python3 -I -c 'import json,sys;d=json.load(sys.stdin);print(eval(sys.argv[1]))' "$1"; }
# starts: 1 (30 min ago, PR 20 min later), 2 (30 min ago, no PR, closed? no: open),
# 3 (3 h ago, PR 3 h after start = too late), 4 (3.5 h ago, PR in 1 h), 5 (30 h ago, out)
s() { echo "{\"t\":$((NOW-$1*60)),\"card\":$2}"; }
{ s 30 1; s 30 2; s 180 3; s 210 4; s 1800 5; echo garbage; } > "$D/s.jsonl"
cat > "$D/gh.json" <<J
[{"title":"#1 a","createdAt":"2026-12-20T11:50:00Z"},
 {"title":"#3 b","createdAt":"2026-12-20T11:30:00Z"},
 {"title":"#4 c","createdAt":"2026-12-20T09:30:00Z"},
 {"title":"#5 d","createdAt":"2026-12-19T06:30:00Z"},
 {"title":"fix #2","createdAt":"2026-12-20T11:40:00Z"}]
J
out=$(run)
chk started 4 "$(echo "$out" | j 'd["started"]')"
chk with_pr 2 "$(echo "$out" | j 'd["with_pr"]')"
chk open 1 "$(echo "$out" | j 'd["open"]')"
chk share 0.67 "$(echo "$out" | j 'd["share"]')"
chk hour0 2 "$(echo "$out" | j 'd["hours"][0]["started"]')"
chk hour3 1 "$(echo "$out" | j 'd["hours"][3]["with_pr"]')"
chk within-wide 3 "$(run --within 4 | j 'd["with_pr"]')"
rm "$D/s.jsonl"; chk no-log null "$(run)"
: > "$D/s.jsonl"; chk empty-share None "$(run | j 'd["share"]')"
touch "$D/gh.fail"; chk gh-fail null "$(run)"; rm "$D/gh.fail"
echo 'x' > "$D/gh.json"; chk bad-json null "$(run)"
"$T" --hours 0 2>/dev/null; chk usage 2 $?
exit $fail
