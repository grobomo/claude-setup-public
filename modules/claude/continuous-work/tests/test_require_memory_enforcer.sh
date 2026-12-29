#!/bin/bash
# Tests require-memory-enforcer.py (#4004) and
# tools/list-unenforced-memories, with a temp HOME.
R=$(cd "$(dirname "$0")/../../../.." && pwd)
H="${HOOK:-$R/modules/claude/continuous-work/require-memory-enforcer.py}"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
M="$T/.claude/projects/p/memory"; mkdir -p "$M"
fail=0
FB=$'---\nname: x\nmetadata:\n  type: feedback\n---\n\nRule.\n'
GOOD="${FB}Enforced by: modules/claude/x/check.py"$'\n'
run() { # $1 want, $2 name, $3 tool, $4 json tool_input
  printf '{"tool_name":"%s","tool_input":%s}' "$3" "$4" |
    python3 -I "$H" 2>/dev/null; rc=$?
  if [ "$rc" = "$1" ]; then echo "ok   $2"
  else echo "FAIL $2: want $1 got $rc"; fail=1; fi
}
w() { # $1 path, $2 content -> Write tool_input json
  python3 -I -c 'import json,sys
print(json.dumps({"file_path":sys.argv[1],"content":sys.argv[2]}))' "$1" "$2"
}
e() { # $1 path, $2 old, $3 new -> Edit tool_input json
  python3 -I -c 'import json,sys
print(json.dumps({"file_path":sys.argv[1],"old_string":sys.argv[2],
"new_string":sys.argv[3]}))' "$1" "$2" "$3"
}
run 0 "allow feedback with path" Write "$(w "$M/a.md" "$GOOD")"
run 0 "allow dl- key" Write "$(w "$M/a.md" "${FB}Enforced by: dl-d30f3bd7")"
run 0 "allow none: WHY" Write \
  "$(w "$M/a.md" "${FB}Enforced by: none: taste, no machine check")"
run 2 "deny feedback without line" Write "$(w "$M/a.md" "$FB")"
run 2 "deny none: too short" Write \
  "$(w "$M/a.md" "${FB}Enforced by: none: later")"
run 2 "deny empty value" Write "$(w "$M/a.md" "${FB}Enforced by:")"
run 0 "allow non-feedback" Write \
  "$(w "$M/a.md" $'---\nname: u\ntype: user\n---\nfact\n')"
run 0 "allow MEMORY.md" Write "$(w "$M/MEMORY.md" "$FB")"
run 0 "allow non-memory path" Write "$(w "$T/notes/a.md" "$FB")"
printf '%s' "$GOOD" > "$M/b.md"
run 2 "deny Edit removing line" Edit \
  "$(e "$M/b.md" "Enforced by: modules/claude/x/check.py" "")"
run 0 "allow Edit keeping line" Edit "$(e "$M/b.md" "Rule." "Rule 2.")"
run 0 "fail open on bad json" Write '"x"'
# backfill tool lists only the bare feedback file
printf '%s' "$FB" > "$M/bare.md"
printf '%s' "$FB" > "$M/MEMORY.md"
printf -- $'---\ntype: user\n---\nx\n' > "$M/user.md"
out=$(HOME="$T" python3 -I "$R/tools/list-unenforced-memories")
if [ "$out" = "$M/bare.md" ]; then echo "ok   tool lists only bare.md"
else echo "FAIL tool output: $out"; fail=1; fi
exit $fail
