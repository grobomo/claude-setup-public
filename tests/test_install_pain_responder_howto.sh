#!/bin/bash
# Test (#2003): the pain responder how-to's sudo plan uses only
# commands and paths the draft unit supports, code blocks fit 38
# columns, and each block passes shellcheck.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
HOWTO=${HOWTO:-$D/wiki/howto/install-pain-responder.md}
DRAFT=${DRAFT:-$D/modules/pain/pain-responder.service.draft}
UNIT=pain-responder.service
fail=0
bad() { echo "FAIL: $*"; fail=1; }

head -3 "$HOWTO" | grep -q '^<!-- Index: ' || bad "no Index line"

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
awk -v d="$T" '/^```/{if(o){o=0;close(f)}else{o=1;k++;f=d"/b"k}
  next} o{print > f}' "$HOWTO"

plan=$(grep -l '^SUDO PLAN' "$T"/b* | head -1)
[ -n "$plan" ] || bad "no SUDO PLAN block"
if [ -n "$plan" ]; then
  # the three steps the card asks for
  for c in 'install -m 0644' 'systemctl daemon-reload' \
      "systemctl enable --now \$U"; do
    grep -qF -- "$c" "$plan" || bad "plan lacks: $c"
  done
  # each variable names the unit or a path in the draft
  grep -q "^U=$UNIT\$" "$plan" || bad "plan U is not $UNIT"
  p=$(sed -n 's/^P=//p' "$plan")
  grep -qF "$p/responder.py" "$DRAFT" \
    || bad "plan path $p not in the draft ExecStart"
  grep -qF "\$P/\$U.draft" "$plan" || bad "plan copies wrong file"
  [ "$(basename "$DRAFT")" = "$UNIT.draft" ] \
    || bad "draft name is not $UNIT.draft"
  # every command word is an allowed one
  sed '1d' "$plan" | grep -vE '^[A-Z]=' | awk '{print $1}' \
    | sort -u | while read -r w; do
      case $w in install|systemctl) ;;
        *) echo "FAIL: plan runs '$w'"; exit 1;; esac
    done || fail=1
fi

# draft paths the how-to's checks rely on
for k in 'HUB_SOCKET=%t/claude-hub/hub.sock' \
    'SupplementaryGroups=claude-hub' 'StateDirectory=pain-responder' \
    'PAIN_SPOOL_DIR=%S/pain-responder'; do
  grep -qF -- "$k" "$DRAFT" || bad "draft lacks $k"
done

for f in "$T"/b*; do
  awk -v f="$f" 'length>38{print "FAIL: >38 cols: " $0; e=1}
    END{exit e}' "$f" || fail=1
  { echo '#!/bin/bash'; grep -v '^SUDO PLAN' "$f"; } > "$f.sh"
  shellcheck -e SC2034 "$f.sh" || bad "shellcheck: $(head -2 "$f")"
done

[ "$fail" -eq 0 ] && echo "PASS"
exit "$fail"
