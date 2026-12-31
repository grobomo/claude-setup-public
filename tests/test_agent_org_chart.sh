#!/bin/bash
# Test (#3878, part of #1728): wiki/howto/agent-org-chart.md names
# every unit, clock job and part, each entry has all its fields,
# and no code line is wider than 38 columns (phone).
cd "$(dirname "$0")/.." || exit 1
page=wiki/howto/agent-org-chart.md
fail=0
bad() { echo "FAIL: $*"; fail=1; }
[ -f "$page" ] || { echo "FAIL: no $page"; exit 1; }
grep -q '^<!-- Index: ' "$page" || bad "no Index line"
grep -q '^## Overlap list' "$page" || bad "no Overlap list"
grep -q '^## Gap list' "$page" || bad "no Gap list"
want=$(
  find modules -name '*.service' -o -name '*.timer' |
    sed 's|.*/||; s|$| (unit)|'
  for d in jobs.d user-jobs.d user-jobs-fast.d; do
    for f in modules/clock/"$d"/*.json; do
      b=${f##*/}; echo "${b%.json} (clock job)"
    done
  done
  # #4420: named parts come from the sensor (core parts + the worker
  # roster), not from a list kept here
  tools/check-org-chart-live --named | sed 's/$/ (part)/'
)
n=0
while IFS= read -r w; do
  n=$((n + 1))
  grep -qxF "### $w" "$page" || bad "no entry for $w"
done <<< "$want"
[ "$n" -ge 100 ] || bad "only $n parts found: wrong cwd?"
# every entry has each field exactly once
awk '
function chk(   i) {
  if (name == "") return
  for (i = 1; i <= nf; i++)
    if (seen[f[i]] != 1)
      printf "FAIL: %s: field %s x%d\n", name, f[i], seen[f[i]]
}
BEGIN { nf = split("Does Starts Restarts Watched by|Reports to|Channel|Level does", f, "|")
  f[1]="Does"; f[2]="Starts"; f[3]="Restarts"; f[4]="Watched by"; f[5]="Reports to"; f[6]="Channel"; f[7]="Level does"; nf=7 }
/^## / { chk(); name = "" }
/^### / { chk(); name = substr($0, 5); delete seen }
name != "" { for (i = 1; i <= nf; i++) if (index($0, "- " f[i] ": ") == 1) seen[f[i]]++ }
END { chk() }
' "$page" > /tmp/org-chart-fields.$$
if [ -s /tmp/org-chart-fields.$$ ]; then
  head -5 /tmp/org-chart-fields.$$; fail=1
fi
rm -f /tmp/org-chart-fields.$$
# code lines (fenced or indented) at most 38 columns
awk '
/^```/ { c = !c; next }
(c || /^    /) && length($0) > 38 {
  printf "FAIL: code line %d is %d columns\n", NR, length($0); bad = 1 }
END { exit bad }' "$page" || fail=1
[ $fail = 0 ] && echo "ok: agent org chart complete ($n entries)"
exit $fail
