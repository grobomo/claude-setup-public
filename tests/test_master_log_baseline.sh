#!/bin/bash
# tools/master-log-baseline: build, new kind, rate spike, gone quiet, no lowering, daily cap, shadow only (#2894)
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=${MLB_TOOL:-$R/tools/master-log-baseline}
FX=$R/tests/fixtures/master-log-baseline
NOW=2026-12-20T12:00:00Z
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
fails=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fails=$((fails+1)); }
has() { grep -q -- "$2" <<<"$1" && ok "$3" || { bad "$3"; echo "$1" | sed 's/^/   /'; }; }
hasnt() { grep -q -- "$2" <<<"$1" && { bad "$3"; echo "$1" | sed 's/^/   /'; } || ok "$3"; }
run() { python3 -I "$T" "$@"; }

run build --now $NOW --out-dir "$W" "$FX/history.jsonl" >/dev/null || bad "build exits 0"
B=$W/baseline/jobs.json
[ -f "$B" ] && ok "baseline/jobs.json written" || bad "baseline/jobs.json written"
b=$(cat "$B")
has "$b" '"job.done"' "baseline knows job.done"
hasnt "$b" 'job.failed' "failed kinds not learned"
hasnt "$b" 'job.hot' "level 2 lines not learned"
hasnt "$b" 'job.own' "origin=masterlog lines not learned"
has "$b" '"job.late": {"median": 0, "p95": 0' "sparse kind has p95 0"

out=$(run check --now $NOW --out-dir "$W" --expected "$FX/expected.txt" "$FX/history.jsonl" "$FX/recent.jsonl")
has "$out" 'level 1 jobs job.new: new kind' "new kind flagged level 1"
has "$out" 'level 3 jobs job.late: rate spike' "rate spike flagged, level 3 line kept at 3"
has "$out" 'level 3 jobs job.brandnew: new kind' "level 3 new kind is never lowered"
has "$out" 'level 2 jobs job.tick: gone quiet' "expected kind gone quiet flagged level 2"
hasnt "$out" 'job.done' "normal kind not flagged"
hasnt "$out" 'job.own' "origin=masterlog event not flagged"
n2=$(grep -c 'level 2 cap ' <<<"$out"); [ "$n2" = 5 ] && ok "cap: 5 level 2 flags" || bad "cap: 5 level 2 flags (got $n2)"
n1=$(grep -c 'level 1 cap ' <<<"$out"); [ "$n1" = 3 ] && ok "cap: 2 level 1 flags plus noisy note" || bad "cap: level 1 (got $n1)"
has "$out" 'baseline.noisy' "one baseline noisy note"
[ "$(grep -c baseline.noisy <<<"$out")" = 1 ] && ok "noisy note only once" || bad "noisy note only once"

# shadow only: only shadow.jsonl and baseline/ exist; rerun adds nothing; inputs untouched
ls "$W" | sort | tr '\n' ' ' | grep -qx 'baseline shadow.jsonl ' && ok "only shadow.jsonl and baseline/ written" || bad "only shadow.jsonl and baseline/ written"
l1=$(wc -l <"$W/shadow.jsonl")
out2=$(run check --now $NOW --out-dir "$W" --expected "$FX/expected.txt" "$FX/history.jsonl" "$FX/recent.jsonl")
[ -z "$out2" ] && [ "$(wc -l <"$W/shadow.jsonl")" = "$l1" ] && ok "rerun in the same hour adds nothing" || bad "rerun adds nothing"
# the cap is per day: a later run the same day still has no level 2 for 'cap'
out3=$(run check --now 2026-12-20T14:00:00Z --out-dir "$W" --expected "$FX/expected.txt" "$FX/history.jsonl" "$FX/recent.jsonl")
hasnt "$out3" 'level 2 cap ' "daily cap holds across runs"
# a part with no baseline gives no new-kind flags
W2=$W/empty; mkdir "$W2"
e=$(run check --now $NOW --out-dir "$W2" "$FX/recent.jsonl")
[ -z "$e" ] && ok "no baseline: no flags" || bad "no baseline: no flags"
# missing input files are fine
run check --now $NOW --out-dir "$W" "$W/none.jsonl" >/dev/null && ok "missing input ok" || bad "missing input ok"

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
