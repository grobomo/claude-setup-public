#!/bin/bash
# #2143: the BUILT worker prompt (ROUTE_PROMPT_ONLY=1, fake gh and
# board, as in test_route_effort.sh) has the bounded --wait
# (#3773) and both no-polling rules.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC=${ROUTE_START:-$ROOT/tools/route-start}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
mkdir -p "$T/bin" "$T/home/claude-setup-public"
cat > "$T/bin/gh" <<G
#!/bin/bash
case "\$1 \$2" in
  "api user") echo owner ;;
  "issue view") cat "$T/issue.json" ;;
  *) exit 1 ;;
esac
G
printf '#!/bin/bash\nexit 0\n' > "$T/aw"
chmod +x "$T"/bin/* "$T/aw"
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' > "$T/board.env"
echo '{"state":"OPEN","title":"t","body":"b","labels":[],"comments":[]}' \
  > "$T/issue.json"
P=$(env PATH="$T/bin:$PATH" HOME="$T/home" GH="$T/bin/gh" \
  BOARD_CONFIG="$T/board.env" BOARD_CMD="" ROUTE_OUT="$T/ro" \
  ROUTE_OWNER=owner STATE_DIR="$T/st" SECRETARY_DB="$T/none.db" \
  ROUTE_SCOPE="" AS_WORKER="$T/aw" ROUTE_OOM_ADJ=0 \
  ROUTE_PROMPT_ONLY=1 "$(command -v python3)" -I "$SRC" claude2 7 2>&1)
fail=0
for t in '--wait STATUSFILE' 'No other polling (no sleep loops' 'Never loop on git ls-remote'; do
  if printf '%s' "$P" | grep -qF -- "$t"; then echo "PASS  $t"
  else echo "FAIL  $t"; fail=1; fi
done
[ "$fail" -eq 0 ] || printf '%s\n' "$P" | head -5
exit $fail
