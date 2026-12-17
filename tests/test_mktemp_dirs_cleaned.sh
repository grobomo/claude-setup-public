#!/usr/bin/env bash
# Every `mktemp -d` folder in a shell script must be deleted when the
# script ends (#1016): tests left ~500 /tmp/tmp.* folders a day on the
# root disk, and systemd removes them only after 10 days.
# Rules, per shell file (*.sh, or a sh/bash shebang), outside heredocs
# and comments:
#   keep   the folder name is stored: VAR=$(mktemp -d ...). An inline
#          $(mktemp -d) (an argument, or XDG_RUNTIME_DIR=$(mktemp -d)
#          cmd) can never be removed.
#   trap   each such VAR is named in a `trap ...` line (or the trap
#          calls a function that names it).
#   exec   no top-level `exec CMD` after the trap: exec replaces the
#          shell, so its EXIT trap never runs. Run CMD plainly; the
#          script still ends with CMD's exit code.
# Opt-out for a deliberate keep: a `keeps-tmp: REASON` comment on the
# mktemp line.
# Usage: test_mktemp_dirs_cleaned.sh [ROOT]   (default: this repo;
# first checks its own fixtures, so a broken checker cannot pass.)
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
root=${1:-$here}

check() { # $1 = dir; prints one "FAIL file:line: why" per problem
python3 -I - "$1" <<'PY'
import os, re, subprocess, sys
root = sys.argv[1]
MK = re.compile(r"\$\(\s*mktemp\s+(-\w*d\w*)\b[^)]*\)")
STORED = re.compile(r"(?:^\s*|[;&|{(!]\s*|\b(?:then|do|else)\s+)"
                    r"(?:(?:local|export|readonly)\s+)?(\w+)="
                    r"(?:\$\{\w+:-)?\"?$")
AFTER = re.compile(r"^\"?\}?\"?\s*(?:$|[;&|)#}]|\|\||&&)")
HEREDOC = re.compile(r"<<-?\s*(['\"]?)(\w+)\1")
EXEC = re.compile(r"^exec\s+(?![0-9]*[<>&])\S")
FUNC = re.compile(r"^\s*(?:function\s+)?(\w+)\s*\(\)\s*\{?")


def files():
    try:
        out = subprocess.run(["git", "-C", root, "ls-files", "-co",
                              "--exclude-standard"], capture_output=True,
                             text=True, check=True).stdout.split("\n")
    except Exception:
        out = [os.path.relpath(os.path.join(d, f), root)
               for d, _, fs in os.walk(root) for f in fs]
    for rel in out:
        p = os.path.join(root, rel)
        if not rel or not os.path.isfile(p) or os.path.islink(p):
            continue
        if rel.endswith(".sh"):
            yield rel, p
            continue
        try:
            with open(p, "rb") as fh:
                first = fh.readline(200)
        except OSError:
            continue
        if re.match(rb"#!.*\b(ba)?sh\b", first):
            yield rel, p


def code_lines(text):
    """(lineno, raw line, masked line) outside heredoc bodies and
    comments. Masked: text in single quotes, an escaped \\$ and a
    trailing comment become spaces (data, not code)."""
    end, sq = None, False
    for n, line in enumerate(text.split("\n"), 1):
        if end is not None:
            if line.strip() == end:
                end = None
            continue
        if not sq and line.lstrip().startswith("#"):
            continue
        out, i, dq = [], 0, False
        while i < len(line):
            c = line[i]
            if sq:
                sq = c != "'"
                out.append(" ")
            elif c == "\\":
                out.append("  "[:len(line[i:i + 2])])
                i += 1
            elif c == "'" and not dq:
                sq = True
                out.append(" ")
            elif c == '"':
                dq = not dq
                out.append(c)
            elif c == "#" and not dq and (i == 0 or line[i - 1] in " \t;"):
                break
            else:
                out.append(c)
            i += 1
        masked = "".join(out)
        for m in HEREDOC.finditer(line):  # quoted words are masked
            if masked[m.start():m.start() + 2] == "<<":
                end = m.group(2)
                break
        yield n, line, masked


bad = 0
for rel, p in files():
    try:
        text = open(p, encoding="utf-8", errors="replace").read()
    except OSError:
        continue
    if "mktemp" not in text:
        continue
    lines = list(code_lines(text))
    traps = [(n, l) for n, l, k in lines if re.match(r"\s*trap\s", k)
             or re.search(r"[;&|]\s*trap\s", k)]
    trap_text = " ".join(l for _, l in traps)
    # function bodies named by a trap count as part of the trap
    funcs, cur = {}, None
    for n, l, k in lines:
        m = FUNC.match(k)
        if m:
            cur = m.group(1)
            funcs[cur] = l
        elif cur:
            funcs[cur] += " " + l
            if l.strip() == "}":
                cur = None
    for name, body in funcs.items():
        if re.search(r"\b%s\b" % name, trap_text):
            trap_text += " " + body
    want = []
    for n, l, k in lines:
        for m in MK.finditer(k):
            if "keeps-tmp:" in l:
                continue
            pre = STORED.search(k[:m.start()])
            if not pre or not AFTER.match(k[m.end():]):
                print("FAIL %s:%d: $(mktemp -d) not stored in a variable,"
                      " so nothing can delete it: %s" % (rel, n, l.strip()))
                bad += 1
                continue
            want.append((n, pre.group(1), l))
    for n, var, l in want:
        if not re.search(r"\$\{?%s\b" % var, trap_text):
            print("FAIL %s:%d: no trap deletes $%s (add: trap 'rm -rf "
                  "\"$%s\"' EXIT): %s" % (rel, n, var, var, l.strip()))
            bad += 1
    if want and traps:
        first = traps[0][0]
        for n, l, k in lines:
            if n > first and EXEC.match(k):
                print("FAIL %s:%d: exec replaces the shell, so the EXIT "
                      "trap never deletes the temp dir (drop 'exec'): %s"
                      % (rel, n, l.strip()))
                bad += 1
sys.exit(1 if bad else 0)
PY
}

fail=0
# 1. fixtures: the checker must flag each bad file and pass each good one
F=$(mktemp -d); trap 'rm -rf "$F"' EXIT
w() { printf '%s\n' "#!/bin/sh" "$2" > "$F/$1.sh"; }
w good_trap  'T=$(mktemp -d); trap '\''rm -rf "$T"'\'' EXIT'
w good_func  'T=$(mktemp -d)
bye() {
  rm -rf "$T"
}
trap bye EXIT'
w good_keep  'K=$(mktemp -d) # keeps-tmp: handed to the user'
w good_doc   '# XDG_RUNTIME_DIR=$(mktemp -d) systemd-analyze verify x'
w good_here  'cat > x <<'\''EOF'\''
D=$(mktemp -d)
EOF'
w good_redir 'T=$(mktemp -d); trap '\''rm -rf "$T"'\'' EXIT
exec 2>&1
python3 x'
w good_keepv 'T=${KEEP:-$(mktemp -d)}; [ -n "$KEEP" ] || trap '\''rm -rf "$T"'\'' EXIT'
w bad_notrap 'T=$(mktemp -d)
rm -rf "$T"'
w bad_inline 'XDG_RUNTIME_DIR=$(mktemp -d) systemd-analyze --user verify a'
w bad_arg    'cp a "$(mktemp -d)"'
w bad_exec   'T=$(mktemp -d); trap '\''rm -rf "$T"'\'' EXIT
exec python3 - "$T" <<'\''PY'\''
print(1)
PY'
w bad_other  'T=$(mktemp -d); U=$(mktemp -d); trap '\''rm -rf "$T"'\'' EXIT'
out=$(check "$F")
for b in bad_notrap bad_inline bad_arg bad_exec bad_other; do
  if printf '%s\n' "$out" | grep -q "^FAIL $b.sh:"; then
    echo "ok   fixture $b flagged"
  else echo "FAIL fixture $b not flagged"; fail=1; fi
done
if printf '%s\n' "$out" | grep "^FAIL good_"; then
  echo "FAIL a good fixture was flagged (above)"; fail=1
else echo "ok   good fixtures pass"; fi
if [ "$(printf '%s\n' "$out" | grep -c '^FAIL bad_other.sh:')" = 1 ] &&
   printf '%s\n' "$out" | grep -q 'bad_other.sh:2: no trap deletes \$U'; then
  echo "ok   only the untrapped variable is named"
else echo "FAIL bad_other: want exactly one FAIL, for \$U"; fail=1; fi

# 2. the real tree
if out=$(check "$root"); then
  echo "PASS: every mktemp -d folder in $root shell files is removed"
else
  printf '%s\n' "$out"; fail=1
fi
exit $fail
