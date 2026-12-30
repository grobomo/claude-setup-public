#!/bin/bash
# Tests render-wiki-as-html.py on a small made-up wiki. Needs
# python3-markdown; for a local run without it installed, set
# MDPATH=<folder with the markdown package> (then python3 runs without -I).
# shellcheck disable=SC2016,SC2034
R=$(cd "$(dirname "$0")/.." && pwd)/render-wiki-as-html.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
if [ -n "${MDPATH:-}" ]; then PY() { PYTHONPATH=$MDPATH python3 "$R" "$@"; }
else PY() { python3 -I "$R" "$@"; }; fi
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
W=$T/wiki; O=$T/out; mkdir -p "$W/decisions"
cat > "$W/README.md" <<'M'
# Main page
See [the plan](plan.md) and [decision 1](decisions/0001-x.md#why).
Outside: [a module](../modules/x/README.md). Web: [docs](https://example.com/a.md).
M
cat > "$W/plan.md" <<'M'
# The plan
## One
text
## Two
| a | b |
|---|---|
| 1 | 2 |

## Three
<script>alert(1)</script>
M
cat > "$W/decisions/0001-x.md" <<'M'
# 0001: X
## Why
Back to [main](../README.md).
M
printf '<svg xmlns="http://www.w3.org/2000/svg"/>\n' > "$W/decisions/chart.svg"
out=$(PY "$W" "$O" 2>&1); rc=$?
check "1 exit 0, 3 pages + search page" '[ $rc -eq 0 ] && [ -f "$O/index.html" ] && [ -f "$O/plan.html" ] && [ -f "$O/decisions/0001-x.html" ] && [ -f "$O/search.html" ]'
check "2 .md links -> .html, anchor kept, web link untouched" 'grep -q "href=\"plan.html\"" "$O/index.html" && grep -q "href=\"decisions/0001-x.html#why\"" "$O/index.html" && grep -q "href=\"https://example.com/a.md\"" "$O/index.html"'
check "3 subfolder page links back up" 'grep -q "href=\"../index.html\"" "$O/decisions/0001-x.html"'
check "4 link leaving the wiki: plain text by default" 'grep -q "class=\"outside\"" "$O/index.html" && ! grep -q "modules/x" "$O/index.html"'
check "5 contents box only with 3+ sections" 'grep -q "class=\"toc\"" "$O/plan.html" && ! grep -q "class=\"toc\"" "$O/decisions/0001-x.html"'
# 6, 8, 14: +1 page, the always-built INDEX.html (#1492)
check "6 every page has the CSP (no inline scripts run)" '[ "$(grep -l "Content-Security-Policy" "$O"/*.html "$O"/decisions/*.html | wc -l)" -eq 5 ] && grep -q "script-src .self.;" "$O/plan.html"'
check "7 table rendered, title shown once" 'grep -q "<table>" "$O/plan.html" && [ "$(grep -c "The plan</h1>" "$O/plan.html")" -eq 1 ]'
check "8 search index has every page" '[ "$(grep -o "\"u\":" "$O/search.json" | wc -l)" -eq 4 ]'
check "9 sidebar: page names itself, list in shared nav.js (#4138)" 'grep -q "<nav class=\"side\" data-up=\"\" data-here=\"plan.html\">" "$O/plan.html" && grep -q "data-up=\"../\" data-here=\"decisions/0001-x.html\"" "$O/decisions/0001-x.html" && grep -q "\[\"plan.html\", \"The plan\", \"\"\]" "$O/nav.js" && grep -q "nav.js" "$O/plan.html" && grep -q "li.className = \"here\"" "$O/wiki.js"'
out=$(PY "$W" "$O" --source-url https://example.org/r/blob/main/wiki/ 2>&1)
check "10 --source-url: outside link goes to the source" 'grep -q "href=\"https://example.org/r/blob/main/wiki/../modules/x/README.md\"" "$O/index.html"'
echo "[gone](missing.md)" >> "$W/plan.md"; out=$(PY "$W" "$O" 2>&1); rc=$?
check "11 broken link: exit 1, named, page still written" '[ $rc -eq 1 ] && [[ "$out" == *"plan.md -> missing.md"* ]] && grep -q "class=\"broken\"" "$O/plan.html"'
out=$(PY "$T/nowhere" "$O" 2>&1); rc=$?
check "12 no README.md: usage, exit 2" '[ $rc -eq 2 ]'
check "13 images in the wiki are copied (same path)" '[ -f "$O/decisions/chart.svg" ]'
check "14 hidden from search engines: noindex on every page (robots.txt would be ignored under /REPO/)" '[ "$(grep -l "noindex, nofollow" "$O"/*.html "$O"/decisions/*.html | wc -l)" -eq 5 ]'
P="$T/priv"; mkdir -p "$P/plans"; printf '# Gaps here\n[home](../README.md)\n' > "$P/plans/gaps.md"; printf '# Not main\n' > "$P/README.md"
out=$(PY "$W" "$O" --private "$P" 2>&1)
check "15 --private: page at its path, listed under Private, links back work, public main page kept" 'grep -q "\[\"plans/gaps.html\", \"Gaps here\", \"Private\"\]" "$O/nav.js" && grep -q "href=\"../index.html\"" "$O/plans/gaps.html" && grep -q "private wiki: plans/gaps.md" "$O/plans/gaps.html" && ! grep -q "Not main" "$O/index.html"'
out=$(PY "$W" "$O" --private "$T/none" 2>&1); rc=$?
check "16 --private folder missing: exit 2" '[ $rc -eq 2 ]'
echo "---"; W=$(cat "$D/wiki.js" 2>/dev/null || cat "$(dirname "$0")/../wiki.js")
check "17 back-to-top button on every page (#95)" '[[ "$W" == *"b.id = \"totop\""* && "$W" == *"b.hidden = scrollY < 300"* ]] && grep -q "#totop { position: fixed" "$(dirname "$0")/../wiki.css" && [ "$(grep -L "wiki.js" "$O"/*.html "$O"/decisions/*.html | wc -l)" -eq 0 ]'
# 18 (#1428, #1492): INDEX.md is built even when README does not link it; source untouched
I=$T/idx; mkdir -p "$I/wiki/howto"
printf '# Home\nsee INDEX.md\n' > "$I/wiki/README.md"
printf '# A\n<!-- Index: Do A || note -->\n' > "$I/wiki/howto/a.md"
PY "$I/wiki" "$I/out" >/dev/null 2>&1; rc=$?
check "18 INDEX.html lists a page with an Index marker; INDEX.md not written to source (#1428)" '[ $rc -eq 0 ] && grep -q "Do A" "$I/out/INDEX.html" && [ ! -e "$I/wiki/INDEX.md" ]'
# 19 (#1616): every page names its source .md (the comment JS posts it); search page does not
check "19 main carries data-page per page, JS ships with the site (#1616)" 'grep -q "<main data-page=\"plan.md\">" "$O/plan.html" && grep -q "<main data-page=\"decisions/0001-x.md\">" "$O/decisions/0001-x.html" && grep -q "<main data-page=\"\">" "$O/search.html" && grep -q selectionchange "$O/wiki.js"'
# 20-23 (#2881): banner, Claude todo header, light/dark toggle
out=$(PY "$W" "$O" --private "$P" 2>&1)
CSS="$(dirname "$0")/../wiki.css"; TJS="$(dirname "$0")/../theme.js"
check "20 public page says PUBLIC, private page says PRIVATE, with their own class (#2881)" 'grep -q "class=\"kind public\".*<b>PUBLIC</b>" "$O/plan.html" && ! grep -q "<b>PRIVATE</b>" "$O/plan.html" && grep -q "class=\"kind private\".*<b>PRIVATE</b>" "$O/plans/gaps.html" && ! grep -q "<b>PUBLIC</b>" "$O/plans/gaps.html"'
check "21 search page with private pages is marked mixed; results flag private ones" 'grep -q "<b>PUBLIC + PRIVATE</b>" "$O/search.html" && grep -q "\"p\": true" "$O/search.json" && grep -q "\"p\": false" "$O/search.json"'
check "22 every page has the fixed Claude todo header linking to the app root, one level up per folder" '[ "$(grep -l "id=\"topbar\"" "$O"/*.html "$O"/decisions/*.html "$O"/plans/*.html | wc -l)" -eq 6 ] && grep -q "<a id=\"home\" href=\"../\" title=\"Back to the todo list\">Claude todo" "$O/plan.html" && grep -q "<a id=\"home\" href=\"../../\" title" "$O/plans/gaps.html" && grep -q "#topbar { position: fixed; top: 0" "$CSS" && grep -q "padding-top: var(--bar)" "$CSS"'
check "23 theme: saved in localStorage, system default via prefers-color-scheme, script in head, copied" 'grep -q "localStorage.setItem" "$TJS" && grep -q "prefers-color-scheme: dark" "$CSS" && grep -q "id=\"theme\"" "$O/plan.html" && [ -f "$O/theme.js" ] && grep -q "theme.js" "$O/plan.html" && ! grep -q "style=" "$O/plan.html"'
# 24 (#4138): a page's size does not grow with the page count (the
# old sidebar copied every title into every page: 879M of lessons)
C=$T/cap; mkdir -p "$C/w/lessons"; printf '# Home\n' > "$C/w/README.md"
for i in $(seq 1 300); do printf '# Lesson %s with a long title\n' "$i" > "$C/w/lessons/$i.md"; done
PY "$C/w" "$C/o" >/dev/null 2>&1; big=$(wc -c < "$C/o/lessons/1.html")
rm -f "$C"/w/lessons/[2-9]*.md "$C"/w/lessons/1[0-9]*.md; PY "$C/w" "$C/o2" >/dev/null 2>&1
small=$(wc -c < "$C/o2/lessons/1.html")
check "24 page size flat at 300 pages vs few: $small -> $big bytes (#4138)" '[ "$big" -gt 0 ] && [ $((big - small)) -lt 200 ]'
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
