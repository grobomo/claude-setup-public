#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Drift test for wiki/howto/agent-org-chart-view.md (#4408): the
# view must equal a fresh render of agent-org-chart.md, show every
# part, keep code lines within 38 columns and stay ASCII.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T="$R/tools/render-agent-org-chart"
S="$R/wiki/howto/agent-org-chart.md"
V="$R/wiki/howto/agent-org-chart-view.md"
fail=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; fail=1; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# T1 the committed view matches a fresh render
if python3 -I "$T" --check "$S" "$V"; then
  ok "T1 view matches a fresh render"
else
  bad "T1 view drifted: run tools/render-agent-org-chart"
fi

# T2 a hand-edited copy is caught
cp "$V" "$tmp/view.md"
sed -i '0,/^- /s/^- /- EDITED /' "$tmp/view.md"
if python3 -I "$T" --check "$S" "$tmp/view.md" >/dev/null; then
  bad "T2 hand-edited copy passed --check"
else
  ok "T2 hand-edited copy fails --check"
fi

# T3 every part of the source is in the hierarchy
miss=0
while IFS= read -r n; do
  grep -qF -- "- $n (" "$V" || { echo "  missing: $n"; miss=1; }
done < <(sed -n 's/^### \(.*\) ([^)]*)$/\1/p' "$S")
if [ "$miss" = 0 ]; then ok "T3 every source part shown"
else bad "T3 parts missing from the view"; fi

# T4 every Gap list name is marked
miss=0
while IFS= read -r n; do
  grep -qF -- "- $n" "$V" || { echo "  gap missing: $n"; miss=1; }
done < <(awk '/^## /{g=($0=="## Gap list")}
  /^### /{g=0} g && /^- /{sub(/^- /,"");sub(/:.*/,"");print}' "$S")
if [ "$miss" = 0 ]; then ok "T4 every gap listed"; else bad "T4 gaps missing"; fi

# T5 code lines at most 38 columns, ASCII only, Index line
w=$(awk '/^```/{c=!c;next} c && length>38' "$V")
if [ -z "$w" ]; then ok "T5a code lines <= 38"; else bad "T5a wide: $w"; fi
if LC_ALL=C grep -qP '[^\x00-\x7f]' "$V"; then
  bad "T5b non-ASCII"
else
  ok "T5b ASCII only"
fi
if sed -n 2p "$V" | grep -q '^<!-- Index: '; then ok "T5c Index line"; else bad "T5c no Index line on line 2"; fi

# T6 the source is not written by a render
before=$(sha256sum "$S")
python3 -I "$T" "$S" "$tmp/out.md"
if [ "$before" = "$(sha256sum "$S")" ]; then ok "T6 source untouched"; else bad "T6 render changed the source"; fi
# T7 roots are real parts, never a cut phrase (#4410)
cat > "$tmp/s.md" <<'SRC'
## Parts
### a (part)
- Starts: started on demand by systemd (see unit)
- Watched by: b
### b (part)
- Starts: the secretary clock job about every 2 min
- Watched by: a
### clock.service (unit)
- Starts: the long phrase that names nothing known at all here
- Watched by: a
SRC
python3 -I "$T" "$tmp/s.md" "$tmp/v.md"
top=$(awk '/^## Top/{t=1} t&&/^```/{c++;next} t&&c==1' "$tmp/v.md")
if printf '%s\n' "$top" | grep -qx systemd \
  && ! printf '%s\n' "$top" | grep -q 'on demand\| $'; then
  ok "T7a phrase maps to systemd"
else bad "T7a roots: $top"; fi
if grep -qx -- "- the long phrase that names nothing known" \
  "$tmp/v.md" || printf '%s\n' "$top" \
  | grep -qx "the long phrase that names nothing"; then
  ok "T7b cut at a word boundary"
else bad "T7b cut: $top"; fi
if grep -q -- "- clock.service" "$tmp/v.md" \
  && grep -q "^    - b (" "$tmp/v.md"; then
  ok "T7c clock job maps to clock.service"
else bad "T7c clock alias"; fi
exit "$fail"
