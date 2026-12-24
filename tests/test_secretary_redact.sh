#!/bin/bash
# Tests for `secretary redact` (#2812): fake gh serves one comment per
# shellcheck disable=SC2016,SC2034
# file and records PATCHes. No network.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/usr/bin/env python3
import os, sys, json
a = sys.argv[1:]
path = [x for x in a if x.startswith("repos/")][0]
cid = path.rsplit("/", 1)[1]
if "PATCH" in a:
    body = [x for x in a if x.startswith("body=")][0][5:]
    open(os.environ["PATCHES"], "a").write(path + "\n" + body + "\n--\n")
    print("{}"); sys.exit(0)
print(json.dumps({"body": open(os.path.join(os.environ["BODIES"], cid)).read()}))
G
chmod +x "$T/gh"; mkdir "$T/b"
export CLAUDE_AGENT=claude GH=$T/gh PATCHES=$T/patches BODIES=$T/b REPO=o/r SECRETARY_DB=$T/s.db BOARD_CMD=
: > "$PATCHES"
S="python3 -I $ROOT/tools/secretary"
printf '[L4 claude] first foo line\nsecond foo\n<!-- ask: foo? [a|b] -->' > "$T/b/1"
printf 'plain foo' > "$T/b/2"
printf '[L4 claude] only bar\n<!-- ask: foo -->' > "$T/b/3"
printf '[L4 claude] one foo' > "$T/b/4"
out=$($S redact 1 foo baz 2>&1); rc=$?
check "tagged comment is patched" '[ $rc -eq 0 ] && [ "$(grep -c "^repos/o/r/issues/comments/1$" "$PATCHES")" = 1 ]'
check "word replaced everywhere in the text" 'grep -q "^\[L4 claude\] first baz line$" "$PATCHES" && grep -q "^second baz$" "$PATCHES"'
check "marker line stays last and unchanged" '[ "$(grep -B1 "^--$" "$PATCHES" | head -1)" = "<!-- ask: foo? [a|b] -->" ]'
check "one log line, hashes not text" '[ "$(wc -l < "$T/redact.log")" = 1 ] && grep -Eq " o/r 1 old=[0-9a-f]{64} new=[0-9a-f]{64}$" "$T/redact.log" && ! grep -q "baz\|foo" "$T/redact.log"'
: > "$PATCHES"
out=$($S redact 2 foo baz 2>&1); rc=$?
check "untagged comment refused, nothing sent" '[ $rc -ne 0 ] && [ ! -s "$PATCHES" ] && [ "$(wc -l < "$T/redact.log")" = 1 ]'
out=$($S redact 3 foo baz 2>&1); rc=$?
check "OLD only in marker line refused" '[ $rc -ne 0 ] && [ ! -s "$PATCHES" ]'
out=$($S redact 1 nope baz 2>&1); rc=$?
check "OLD missing refused" '[ $rc -ne 0 ] && [ ! -s "$PATCHES" ]'
out=$($S redact 4 foo baz 2>&1)
check "single-line comment: text after tag replaced" 'grep -q "^\[L4 claude\] one baz$" "$PATCHES"'
: > "$PATCHES"
out=$($S redact 1 foo baz --repo x/y 2>&1)
check "--repo picks the repo" 'grep -q "^repos/x/y/issues/comments/1$" "$PATCHES"'
: > "$PATCHES"
printf '[L4 claude] L4 claude text\n<!-- m -->' > "$T/b/5"
out=$($S redact 5 claude bot 2>&1)
check "the tag itself is never changed" 'grep -q "^\[L4 claude\] L4 bot text$" "$PATCHES"'
out=$($S redact abc foo baz 2>&1)
check "bad id is a usage error" 'echo "$out" | grep -q usage'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
