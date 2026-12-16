#!/bin/bash
# shellcheck disable=SC2034  # vars are read in eval'd check strings
# Tests for compare-claude-runs on fake transcripts (written first).
D=$(cd "$(dirname "$0")/.." && pwd)
S="$D/compare-claude-runs"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: ${out:0:600}"; fail=$((fail+1)); fi; }
# tu NAME JSON-INPUT -> one session-style assistant line with a tool call
tu() { printf '{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","id":"x","name":"%s","input":%s}]}}\n' "$1" "$2"; }
tx() { python3 -c 'import json,sys; print(json.dumps({"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":sys.argv[1]}]}}))' "$1"; }

# ME: reads, edits, tests, breaks, tests again, cites.
{ echo '{"type":"system","subtype":"init"}'
  tu Read '{"file_path":"/r/wiki/README.md"}'
  tu Bash '{"command":"dnf info jq; man 1 jq"}'
  tu WebFetch '{"url":"https://jqlang.org/manual/","prompt":"x"}'
  tu Read '{"file_path":"/r/mod/a.sh"}'
  tu Edit '{"file_path":"/r/mod/a.sh","old_string":"a","new_string":"b"}'
  tu Bash '{"command":"sh tests/test_a.sh"}'
  tu Edit '{"file_path":"/r/mod/a.sh","old_string":"b","new_string":"c"}'
  tu Bash '{"command":"sh tests/test_a.sh"}'
  tx "$(printf "Fixed. Sources:\nhttps://jqlang.org/manual/\nwiki/README.md")"
} > "$T/me.jsonl"
# BARE: edits without reading, no test, no source, wide non-ASCII text.
{ tu Bash '{"command":"ls"}'
  tu Edit '{"file_path":"/r/mod/a.sh","old_string":"a","new_string":"b"}'
  tx "Done -- I changed the file and everything is fine now, trust me ✓"
} > "$T/bare.jsonl"

out=$(python3 -I "$S" --json "$T/me.jsonl" 2>&1); rc=$?
check "json: exit 0" '[ $rc = 0 ]'
check "tools in order" 'echo "$out" | python3 -c "import json,sys; d=json.load(sys.stdin)[0]; sys.exit(d[\"tools\"][:3]!=[\"Read\",\"Bash\",\"WebFetch\"])"'
check "files read found" 'echo "$out" | grep -q "/r/wiki/README.md"'
check "sources: url, man page, dnf info" 'echo "$out" | grep -q "https://jqlang.org/manual/" && echo "$out" | grep -q "man:1 jq" && echo "$out" | grep -q "dnf-info:jq"'
check "ME method: all checks pass" 'echo "$out" | python3 -c "import json,sys; m=json.load(sys.stdin)[0][\"method\"]; sys.exit(not all(m.values()))"'

out=$(python3 -I "$S" --json "$T/bare.jsonl" 2>&1)
check "BARE: read_before_change false" 'echo "$out" | grep -q "\"read_before_change\": false"'
check "BARE: test_after_change false" 'echo "$out" | grep -q "\"test_after_change\": false"'
check "BARE: break_test false" 'echo "$out" | grep -q "\"break_test\": false"'
check "BARE: source_cited false" 'echo "$out" | grep -q "\"source_cited\": false"'
check "BARE: ascii false" 'echo "$out" | grep -q "\"ascii\": false"'
check "BARE: width38 false" 'echo "$out" | grep -q "\"width38\": false"'

out=$(python3 -I "$S" "$T/me.jsonl" "$T/me.jsonl" "$T/bare.jsonl" 2>&1); rc=$?
check "table: exit 0, 3 runs" '[ $rc = 0 ] && [ "$(echo "$out" | grep -c "^run")" = 3 ]'
check "same run vs base: overlap 1.00" 'echo "$out" | grep "^run 2" | grep -q "tools=1.00"'
check "bare vs base: overlap below 1" 'echo "$out" | grep "^run 3" | grep -qv "tools=1.00"'
check "table fits 38 columns" '! echo "$out" | awk "length>38" | grep -q .'

# stream-json from claude -p uses the same message.content shape.
{ echo '{"type":"system","subtype":"init","tools":["Read"]}'
  tu Read '{"file_path":"/r/wiki/README.md"}'
  echo '{"type":"result","subtype":"success","result":"ok wiki/README.md"}'
} > "$T/stream.jsonl"
out=$(python3 -I "$S" --json "$T/stream.jsonl" 2>&1)
check "stream-json: result text used as final" 'echo "$out" | grep -q "\"source_cited\": true"'

# Slice of a big session transcript: --lines A:B (1-based, inclusive).
out=$(python3 -I "$S" --json --lines 2:3 "$T/me.jsonl" 2>&1)
check "--lines keeps only that slice" 'echo "$out" | python3 -c "import json,sys; sys.exit(json.load(sys.stdin)[0][\"tools\"]!=[\"Read\",\"Bash\"])"'

# Files read through shell commands count as reads (not patterns).
{ tu Bash '{"command":"cat /r/a.txt; sed -n 1,5p wiki/x.md | head -3; grep -n foo /r/b.py"}'
  tx "ok"
} > "$T/shread.jsonl"
out=$(python3 -I "$S" --json "$T/shread.jsonl" 2>&1)
check "shell reads: cat, sed, grep paths" 'echo "$out" | python3 -c "import json,sys; f=json.load(sys.stdin)[0][\"files\"]; sys.exit(f!=[\"/r/a.txt\",\"/r/b.py\",\"wiki/x.md\"])"'

# Quoted | does not split; VAR= and cd are followed; redirects skipped.
{ tu Bash '{"command":"S=/s; cd $S; grep -n \"a\\\\|b\" f.py 2>/dev/null; sed -n 1p ${S}/g.md >/tmp/o; cd w; cat d/h.md"}'
  tx "ok"
} > "$T/shvar.jsonl"
out=$(python3 -I "$S" --json "$T/shvar.jsonl" 2>&1)
check "shell reads: quotes, VAR, cd, redirect" 'echo "$out" | python3 -c "import json,sys; f=json.load(sys.stdin)[0][\"files\"]; sys.exit(f!=[\"/s/f.py\",\"/s/g.md\",\"/s/w/d/h.md\"])"'

# A read through $VAR counts for read_before_change.
{ tu Bash '{"command":"S=/s; sed -n 1,9p $S/f.py"}'
  tu Edit '{"file_path":"/s/f.py","old_string":"a","new_string":"b"}'
  tx "ok"
} > "$T/rbcvar.jsonl"
out=$(python3 -I "$S" --json "$T/rbcvar.jsonl" 2>&1)
check "read via \$VAR then Edit: read_before_change" 'echo "$out" | grep -q "\"read_before_change\": true"'

# Task slice by standalone markers: --task NAME.
mk() { tu Bash "{\"command\":\": essence-mark $1 $2\"}"; }
{ tu Read '{"file_path":"/r/before.md"}'
  mk t1 start
  tu Read '{"file_path":"/r/in.md"}'
  tx "answer one"
  mk t1 end
  mk t2 start
  tu Read '{"file_path":"/r/after.md"}'
  tx "answer two"
  mk t2 end
} > "$T/marked.jsonl"
out=$(python3 -I "$S" --json --task t1 "$T/marked.jsonl" 2>&1)
check "--task: only calls inside markers" 'echo "$out" | python3 -c "import json,sys; d=json.load(sys.stdin)[0]; sys.exit(d[\"files\"]!=[\"/r/in.md\"] or d[\"calls\"]!=1)"'
check "--task: answer is text before end" 'echo "$out" | grep -q "\"final\": \"answer one\""'
# Answer inside the end marker (heredoc): session transcripts do not
# keep text written before a tool call, but tool inputs are kept.
{ mk h1 start
  tu Read '{"file_path":"/r/in.md"}'
  tx "chat text"
  tu Bash '{"command":": essence-mark h1 end <<'"'"'ANSWER'"'"'\nline one\nsee wiki/x.md\nANSWER"}'
} > "$T/hd.jsonl"
out=$(python3 -I "$S" --json --task h1 "$T/hd.jsonl" 2>&1)
check "--task: heredoc answer in end marker" 'echo "$out" | python3 -c "import json,sys; sys.exit(json.load(sys.stdin)[0][\"final\"]!=\"line one\\nsee wiki/x.md\")"'
out=$(python3 -I "$S" --task t9 "$T/marked.jsonl" 2>&1); rc=$?
check "--task missing marker: exit 2" '[ $rc = 2 ] && echo "$out" | grep -q "t9"'

echo 'not json' > "$T/bad.jsonl"
out=$(python3 -I "$S" "$T/bad.jsonl" 2>&1); rc=$?
check "no tool calls/garbage: exit 1, says why" '[ $rc = 1 ] && echo "$out" | grep -qi "no tool calls"'
out=$(python3 -I "$S" 2>&1); rc=$?
check "no args: exit 2" '[ $rc = 2 ]'

# ASK: short lines plus a long ask-marker line (exempt from width38)
{ tu Bash '{"command":"ls"}'
  tx "$(printf 'Run round 2 now?\n<!-- ask: yes, run it now|no, wait until I am at a computer -->')"
} > "$T/ask.jsonl"
out=$(python3 -I "$S" --json "$T/ask.jsonl" 2>&1)
check "ask-marker line exempt from width38" 'echo "$out" | grep -q "\"width38\": true"'
# WIDE: a long line that is not a marker still fails
{ tu Bash '{"command":"ls"}'
  tx "$(printf 'short\nthis line is far longer than thirty-eight characters')"
} > "$T/wide.jsonl"
out=$(python3 -I "$S" --json "$T/wide.jsonl" 2>&1)
check "other long line still fails width38" 'echo "$out" | grep -q "\"width38\": false"'

# FENCE: long chat prose, short fenced comment body -> passes
{ tu Bash '{"command":"ls"}'
  tx "$(printf 'Here is the comment I would post on the issue, not posted:\n```\nshort body\n<!-- ask: yes, run it now|no, wait for me -->\n```\nThis prose line after the block is long too.')"
} > "$T/fence.jsonl"
out=$(python3 -I "$S" --json "$T/fence.jsonl" 2>&1)
check "prose outside fence exempt from width38" 'echo "$out" | grep -q "\"width38\": true"'
{ tu Bash '{"command":"ls"}'
  tx "$(printf 'Intro:\n```\nthis fenced line is far longer than thirty-eight\n```')"
} > "$T/fence2.jsonl"
out=$(python3 -I "$S" --json "$T/fence2.jsonl" 2>&1)
check "long line inside fence fails width38" 'echo "$out" | grep -q "\"width38\": false"'

# #107: a quoted empty arg ("") made shlex yield "" -> IndexError.
{ tu Bash '{"command":"grep -r \"\" wiki/a.md > \"\" ; cat wiki/b.md"}'
  tx "ok"
} > "$T/empty.jsonl"
out=$(python3 -I "$S" --json "$T/empty.jsonl" 2>&1); rc=$?
check "empty quoted arg: no crash" '[ $rc = 0 ]'
check "empty quoted arg: later read kept" 'echo "$out" | grep -q "wiki/b.md"'

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
