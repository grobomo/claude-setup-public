#!/bin/bash
# Test (#3130): import-maintenance-failures copies root runner journal lines
# into the master log once each. Fake journalctl on PATH, temp MASTER_LOG_DIR.
D=$(cd "$(dirname "$0")/.." && pwd)
J="$D/modules/clock/user-jobs.d"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/state" "$T/home"
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; F=$((F+1)); fi; }
# fake journalctl: entries are "N<TAB>MESSAGE" in $T/j; logs argv; cursor = "cN"
cat > "$T/bin/journalctl" <<'EOF'
#!/bin/bash
echo "$*" >> "$FAKE_T/argv"
after=0; last=0
for a in "$@"; do case $a in --after-cursor=c*) after=${a#--after-cursor=c};; esac; done
while IFS=$'\t' read -r n m; do
  last=$n
  [ "$n" -gt "$after" ] || continue
  [[ " $* " == *" -n 1 "* ]] && continue
  printf '{"__CURSOR":"c%s","MESSAGE":"%s"}\n' "$n" "$m"
done < "$FAKE_T/j"
[[ " $* " == *" -n 1 "* ]] && printf '{"__CURSOR":"c%s","MESSAGE":"x"}\n' "$last"
exit 0
EOF
chmod +x "$T/bin/journalctl"
export FAKE_T="$T"
L="$T/mlog"
run() { HOME="$T/home" XDG_STATE_HOME="$T/state" MASTER_LOG_DIR="$L" MASTER_LOG_JOURNAL=0 PATH="$T/bin:$PATH" "$J/import-maintenance-failures" >"$T/out" 2>&1; }
lines() { if [ -f "$L/master.jsonl" ]; then wc -l < "$L/master.jsonl"; else echo 0; fi; }
CF="$T/state/claude-setup/import-maintenance-failures.cursor"
printf '1\tmaintenance.failed job old exit 1\n' > "$T/j"
chk "executable, manifest" "[ -x '$J/import-maintenance-failures' ] && python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(0 if m[\"every\"] and m[\"timeout\"] else 1)' '$J/import-maintenance-failures.json'"
chk "no cursor: run ok" "run"
chk "no cursor: nothing imported" "[ \$(lines) = 0 ]"
chk "no cursor: cursor saved" "[ \"\$(cat '$CF')\" = c1 ]"
printf '2\tmaintenance.failed job dev-tools exit 3\n' >> "$T/j"
chk "run with one line ok" "run"
chk "one line -> one master-log line" "[ \$(lines) = 1 ]"
chk "line is maintenance.failed level 2, job named" "grep -q '\"kind\": *\"maintenance.failed\"' '$L/master.jsonl' && grep -q '\"level\": *2[,}]' '$L/master.jsonl' && grep -q 'job dev-tools failed (exit 3)' '$L/master.jsonl'"
chk "rerun adds no line" "run && [ \$(lines) = 1 ]"
chk "cursor advanced" "[ \"\$(cat '$CF')\" = c2 ]"
printf '3\tmaintenance.failed job bad name exit 1\n4\tmaintenance.failed job a;b exit 1\n5\tmaintenance.failed job ok exit 1x\n6\tother text\n' >> "$T/j"
chk "bad NAME / exit / text: no line" "run && [ \$(lines) = 1 ]"
chk "cursor moved past skipped lines" "[ \"\$(cat '$CF')\" = c6 ]"
chk "argv holds _UID=0 and tag" "grep -q '_UID=0 -t claude-maint' '$T/argv'"
chk "master-log failure keeps cursor" "printf '7\tmaintenance.failed job z exit 2\n' >> '$T/j'; MASTER_LOG_BIN=/bin/false run; [ \"\$(cat '$CF')\" = c6 ]"
chk "then retried ok" "run && [ \$(lines) = 2 ]"
chk "listed by jobs.py" "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^import-maintenance-failures'"
echo "$P passed, $F failed"; [ "$F" = 0 ]
