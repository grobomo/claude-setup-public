#!/bin/bash
# #3319: guard: every tests/phase5/test_*.py is mapped to each repo file it reads
# (lesson 1913, part of #1728). A test that reads a file its local-tests map does not
# list is skipped when that file changes, so main goes red unseen. "Reads" = an import
# of a module in modules/phase5 or tests/phase5, or a path it names under modules/,
# tools/ or wiki/ (as "a/b" or as quoted os.path.join parts) that is a file in the repo.
# Mapped = some tools/local-tests.d/*.conf line whose prefix is that file or a parent
# dir, and whose command runs that test. One UNMAPPED line per gap; exit 1 on any.
# KNOWN_GAPS ("TEST:PATH") lists gaps on main when this landed; a listed gap that is
# now mapped (or gone) is refused as stale, so the list only shrinks.
# Usage: test_phase5_tests_read_mapped.sh [ROOT]   (default: self-test plus repo)
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)

# Each line: TEST:PATH. All were gaps on origin/main at 2026-12-26 (#3319).
KNOWN_GAPS="
test_events_export.py:modules/phase5/metrics.py
test_events_export.py:tests/phase5/gen_seed.py
test_events_export.py:modules/hub/routes.py
test_events_export.py:modules/phase5/README.md
test_builds_tick_import.py:modules/hub/stub/hub-stub.py
test_replies_live.py:modules/hub/stub/hub-stub.py
test_draft_shadow_reply.py:modules/runner/roles/secretary.json
test_review_tick.py:tools/route-prs
test_review_tick.py:tools/self-merge-pr
test_review_tick.py:wiki/README.md
test_shadow_report_hub.py:modules/phase5/ledger.py
test_shadow_tick.py:modules/ingest/ingest.py
test_shadow_tick.py:tools/draft-shadow-reply
test_verdict_mirror.py:modules/claude/continuous-work/guard-protected-merge.py
"
KNOWN_GAPS=${P5_KNOWN_GAPS-$KNOWN_GAPS}  # fixture runs pass P5_KNOWN_GAPS=
# Why each is still open: the first two are #3318's (its conf PR is not on main yet);
# the rest predate this guard and need a conf line in their own card's conf (not
# touched here, one card owns each conf). wiki/README.md and tools/self-merge-pr in
# test_review_tick.py are also named as PR-diff data; mapping them is still cheap.

scan() {  # scan ROOT: print one line per problem, return 1 if any
  python3 -I - "$1" "$KNOWN_GAPS" <<'PY'
import glob, os, re, sys
root = sys.argv[1]
known = set(l.strip() for l in sys.argv[2].splitlines() if l.strip())
MODDIRS = ["modules/phase5", "tests/phase5"]
QSEQ = re.compile(r'"(modules|tools|wiki)"((?:\s*,\s*"[^"]+")*)')
SLASH = re.compile(r'''["'/]((?:modules|tools|wiki)/[A-Za-z0-9_.\-/]+)''')
def exists(p):
    return os.path.exists(os.path.join(root, p))
def reads(test, text):
    out = set()
    for m in re.finditer(r'^\s*(?:import\s+([\w, ]+)|from\s+(\w+)\s+import)', text, re.M):
        names = [n.strip().split()[0] for n in (m.group(1) or m.group(2)).split(",") if n.strip()]
        for n in names:
            for d in MODDIRS:
                p = d + "/" + n + ".py"
                if exists(p):
                    out.add(p)
    for m in QSEQ.finditer(text):
        parts = [m.group(1)] + re.findall(r'"([^"]+)"', m.group(2))
        while parts and not exists("/".join(parts)):
            parts.pop()
        p = "/".join(parts)
        if len(parts) > 1 and os.path.isfile(os.path.join(root, p)):
            out.add(p)
    for m in SLASH.finditer(text):
        p = m.group(1).rstrip("/.")
        if os.path.isfile(os.path.join(root, p)):
            out.add(p)
    out.discard(test)
    return sorted(out)
lines = []
for c in sorted(glob.glob(os.path.join(root, "tools/local-tests.d/*.conf"))):
    for l in open(c, encoding="utf-8"):
        if "\t" in l and not l.startswith("#"):
            pre, cmd = l.rstrip("\n").split("\t", 1)
            lines.append((pre, cmd))
def mapped(path, test):
    full = os.path.join(root, path)
    key = path + "/" if os.path.isdir(full) else path
    for pre, cmd in lines:
        if test not in cmd.split():
            continue
        if os.path.isfile(os.path.join(root, pre)):
            if pre == path:
                return True
        elif key.startswith(pre):
            return True
    return False
bad = 0
seen = set()
for f in sorted(glob.glob(os.path.join(root, "tests/phase5/test_*.py"))):
    test = os.path.relpath(f, root)
    for p in reads(test, open(f, encoding="utf-8").read()):
        gap = os.path.basename(test) + ":" + p
        if mapped(p, test):
            if gap in known:
                print("STALE: %s is mapped; remove it from KNOWN_GAPS" % gap); bad = 1
                seen.add(gap)
            continue
        seen.add(gap)
        if gap not in known:
            print("UNMAPPED: %s reads %s, but no tools/local-tests.d/*.conf line maps %s to a command running it" % (test, p, p)); bad = 1
for g in sorted(known - seen):
    print("STALE: %s is no longer a gap; remove it from KNOWN_GAPS" % g); bad = 1
sys.exit(bad)
PY
}

if [ $# -ge 1 ]; then scan "$1"; exit $?; fi

P=0; F=0
t() { if eval "$2"; then P=$((P+1)); echo "ok   $1"; else F=$((F+1)); echo "FAIL $1"; fi; }
out=$(scan "$HERE"); rc=$?
t "real tree passes" "[ $rc = 0 ]"
[ -n "$out" ] && echo "$out"

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/tests/phase5" "$T/modules/phase5" "$T/tools/local-tests.d"
: >"$T/modules/phase5/a.py"; : >"$T/modules/phase5/b.py"; : >"$T/tools/x"
printf 'import a\nP = os.path.join(R, "tools", "x")\n' >"$T/tests/phase5/test_a.py"
C="$T/tools/local-tests.d/a.conf"
printf 'modules/phase5/\tpython3 -I tests/phase5/test_a.py\n' >"$C"
printf 'tools/x\tpython3 -I tests/phase5/test_a.py\n' >>"$C"
t "fixture all mapped passes" "P5_KNOWN_GAPS='' bash '$0' '$T' >/dev/null"
printf 'from b import f\n# reads "modules/phase5/b.py" too\n' >"$T/tests/phase5/test_b.py"
out=$(P5_KNOWN_GAPS='' bash "$0" "$T"); rc=$?
t "fixture unmapped read exits non-zero" "[ $rc != 0 ]"
t "output names test and path" "echo '$out' | grep -q 'test_b.py reads modules/phase5/b.py'"
printf 'modules/phase5/b.py\tpython3 -I tests/phase5/test_OTHER.py\n' >>"$C"
t "a line for another test does not count" "! P5_KNOWN_GAPS='' bash '$0' '$T' >/dev/null"
printf 'modules/\tpython3 -I tests/phase5/test_b.py\n' >>"$C"
t "a parent dir prefix counts" "P5_KNOWN_GAPS='' bash '$0' '$T' >/dev/null"
printf 'modules/phase5/a\tpython3 -I tests/phase5/test_b.py\n' >"$T/tools/local-tests.d/b.conf"
t "missing names are ignored" "P5_KNOWN_GAPS='' bash '$0' '$T' >/dev/null"
echo "pass=$P fail=$F"
[ "$F" = 0 ]
