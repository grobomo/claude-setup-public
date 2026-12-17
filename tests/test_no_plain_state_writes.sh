#!/usr/bin/env bash
# No NEW plain open(PATH, "w") writes in modules/ and tools/ (#1102).
# open(..., "w") empties the file before writing; a full disk or a
# kill leaves it empty or half (#1095). State files (cursors, seen
# lists, flags) must use tools/atomic_write.py write_atomic().
#
# Rule, per Python file (.py or a python3 shebang; tests skipped):
# - Counted: a call open(...) with a "w"/"wb"/"wt"/"w+" mode literal.
#   Found with tokenize, so comments and docstrings do not count.
# - Not counted: the temp half of an atomic write (the path argument
#   mentions "tmp"), or a `plain-write: REASON` comment on the line
#   (for logs, one-shot outputs, lock files, repo source edits).
# - Ratchet: tests/plain-writes-todo.txt lists "PATH COUNT" for the
#   sites not swept yet. More than COUNT fails (a new plain write).
#   Fewer prints a note only (lower the number in a sweep PR); a
#   FAIL would turn red every open PR that removes a plain write.
# Usage: test_no_plain_state_writes.sh [ROOT]  (default: this repo).
# It first checks its own fixtures, so a broken checker cannot pass.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
root=${1:-$here}

check() { # $1 = root dir, $2 = todo file; one "FAIL ..." per problem
python3 -I - "$1" "$2" <<'PY'
import io, os, sys, tokenize
root, todo_path = sys.argv[1], sys.argv[2]
MODES = {"w", "wb", "wt", "w+", "wb+", "w+b"}


def is_python(p, name):
    if name.endswith(".py"):
        return True
    if "." in name:
        return False
    try:
        with open(p, "rb") as f:
            first = f.readline(200)
    except OSError:
        return False
    return first.startswith(b"#!") and b"python3" in first


def plain_writes(p):
    """Line numbers of plain open(..., "w") calls in file p."""
    src = open(p, encoding="utf-8", errors="replace").read()
    lines = src.split("\n")
    try:
        toks = [t for t in tokenize.generate_tokens(io.StringIO(src).readline)
                if t.type not in (tokenize.NL, tokenize.NEWLINE,
                                  tokenize.COMMENT, tokenize.INDENT,
                                  tokenize.DEDENT)]
    except (tokenize.TokenError, SyntaxError) as e:
        print(f"FAIL {p}: cannot tokenize ({e})")
        return []
    hits = []
    for i, t in enumerate(toks):
        if not (t.type == tokenize.NAME and t.string == "open"
                and i + 1 < len(toks) and toks[i + 1].string == "("):
            continue
        if i and toks[i - 1].string in (".", "def"):
            continue  # os.open / io.open / a method named open
        depth, arg, first, mode = 0, 0, "", None
        for u in toks[i + 1:]:
            if u.string in "([{" and u.type == tokenize.OP:
                depth += 1
                continue
            if u.string in ")]}" and u.type == tokenize.OP:
                depth -= 1
                if depth == 0:
                    break
                continue
            if depth == 1 and u.string == "," and u.type == tokenize.OP:
                arg += 1
                continue
            if arg == 0:
                first += u.string
            elif depth == 1 and u.type == tokenize.STRING:
                try:
                    v = eval(u.string, {"__builtins__": {}})
                except Exception:
                    continue
                if isinstance(v, str) and v in MODES:
                    mode = v
        n = t.start[0]
        if mode and "tmp" not in first.lower() \
                and "plain-write:" not in lines[n - 1]:
            hits.append(n)
    return hits


found = {}
for top in ("modules", "tools"):
    for d, ds, fs in os.walk(os.path.join(root, top)):
        ds[:] = [x for x in ds if x not in (".git", "node_modules",
                                            "tests", "__pycache__")]
        for f in fs:
            p = os.path.join(d, f)
            if f.startswith("test_") or not is_python(p, f):
                continue
            h = plain_writes(p)
            if h:
                found[os.path.relpath(p, root)] = h

todo = {}
for raw in open(todo_path, encoding="utf-8"):
    line = raw.split("#", 1)[0].split()
    if len(line) >= 2:
        todo[line[0]] = int(line[1])

for rel, h in sorted(found.items()):
    want = todo.get(rel, 0)
    if len(h) > want:
        print(f"FAIL {rel}:{h[0]}: {len(h)} plain open(..., \"w\") "
              f"(todo list allows {want}). State file: use "
              "write_atomic() from tools/atomic_write.py; log or "
              "one-shot output: add `# plain-write: REASON`")
for rel, want in sorted(todo.items()):
    have = len(found.get(rel, []))
    if have < want:
        print(f"note {rel}: todo list says {want}, found {have}: "
              f"lower it in {os.path.basename(todo_path)}")
PY
}

F=$(mktemp -d); trap 'rm -rf "$F"' EXIT
mkdir -p "$F/modules/m/tests" "$F/tools"
cat > "$F/modules/m/bad.py" <<'EOF'
"""Docstring: open(path, "w") here does not count."""
# open(path, "w") in a comment does not count
with open(state, "w") as f:
    f.write("x")
json.dump(d, open(
    seen,
    mode="w",
))
EOF
cat > "$F/modules/m/good.py" <<'EOF'
with open(path + ".tmp", "w") as f:
    pass
with open(log, "a") as f:
    pass
with open(out, "w") as f:  # plain-write: one-shot report
    pass
fd = os.open(p, os.O_WRONLY)
with os.fdopen(fd, "w") as f:
    pass
x = open(p).read()
EOF
printf '#!/usr/bin/env python3\nopen(s, "wb").write(b"")\n' > "$F/tools/shebang"
printf '#!/bin/sh\necho open\\(s, "w"\\)\n' > "$F/tools/shell"
printf 'open(s, "w")\n' > "$F/modules/m/tests/test_x.py"
printf 'open(s, "w")\nopen(t, "w")\n' > "$F/modules/m/listed.py"
printf 'open(s, "w")\n' > "$F/modules/m/stale.py"
printf 'modules/m/listed.py 2\nmodules/m/stale.py 3 # note\n' > "$F/todo"
out=$(check "$F" "$F/todo")
want="FAIL modules/m/bad.py:3: 2 plain
FAIL tools/shebang:2: 1 plain
note modules/m/stale.py: todo list says 3, found 1"
ok=1
[ "$(echo "$out" | wc -l)" = 3 ] || ok=
while read -r w; do
  echo "$out" | grep -qF -- "$w" || ok=
done <<< "$want"
if [ -z "$ok" ]; then
  echo "FAIL self-test: checker is broken:"; echo "$out"; exit 1
fi
echo "ok   self-test (3 bad fixtures caught, 4 good passed, stale count noted)"

out=$(check "$root" "$root/tests/plain-writes-todo.txt")
[ -n "$out" ] && echo "$out"
echo "$out" | grep -q '^FAIL' && exit 1
echo "ok   no new plain open(..., \"w\") in modules/ or tools/"
