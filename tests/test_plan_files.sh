#!/bin/bash
# Tests for tools/plan_files.py (#877). Usage: bash tests/test_plan_files.sh
# P=path: mutated copy.
D=$(cd "$(dirname "$0")/.." && pwd)
P=${P:-$D/tools/plan_files.py}
export PLAN_FILES_ROOT=$D
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp "$P" "$T/plan_files.py"
PYTHONDONTWRITEBYTECODE=1 python3 -I - "$T" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import plan_files as p
bad = 0
def chk(name, got, want):
    global bad
    ok = got == want
    bad += not ok
    print("PASS " if ok else "FAIL ", name, "" if ok else got)
chk("F1 paths found", p.plan_files("Edit tools/route-start and tests/t.sh, wiki/plans/a.md."),
    ["tests/t.sh", "tools/route-start", "wiki/plans/a.md"])
chk("F2 url ignored", p.plan_files("see https://x.org/tools/y.py"), [])
chk("F3 bare name and dir ignored", p.plan_files("README.md and wiki/lessons/"), [])
chk("F4 parent path ignored", p.plan_files("../tools/z"), [])
chk("F5 empty", p.plan_files(""), [])
chk("F6 overlap", p.overlap(["tools/a", "tools/b"], ["tools/b"]), ["tools/b"])
chk("F7 no overlap", p.overlap(["tools/a"], ["tools/b"]), [])
chk("F8 shared index not an overlap",
    p.overlap(p.plan_files("Add row to wiki/README.md, tools/a"),
              p.plan_files("Add row to wiki/README.md, tools/b")), [])
chk("F9 index globs dropped", p.plan_files("wiki/inventory/projects.md tools/local-tests.d/x.conf wiki/lessons/README.md wiki/plans/a.md"),
    ["wiki/plans/a.md"])
R50 = ("Add a check.\n\nDo not edit [tools/board](https://github.com/o/r/blob/main/tools/board); PR 1662 changes it.\n"
       "Do not edit [tools/flow-line](https://github.com/o/r/blob/main/tools/flow-line).\n"
       "Files: [tools/plan_files.py](https://github.com/o/r/blob/main/tools/plan_files.py), tests/t.sh")
chk("F10 run-50 body: Files: only", p.plan_files(R50), ["tests/t.sh", "tools/plan_files.py"])
chk("F11 no Files: -> no-touch clause dropped",
    p.plan_files("Edit tools/a. Do not edit tools/x; PR 9 owns it.\nAlso tools/b"), ["tools/a", "tools/b"])
chk("F12 don't touch", p.plan_files("Don't change tools/x. Edit tools/y"), ["tools/y"])
chk("F13 Files: section bullets", p.plan_files("## Files\n- tools/a\n- tests/b.sh\n\nDo not edit tools/c"),
    ["tests/b.sh", "tools/a"])
chk("F14 do-not-touch inside Files: line", p.plan_files("Files: tools/x.py. Do not touch tests/y.py"), ["tools/x.py"])
chk("F15 Files: all in no-touch -> whole-text rule", p.plan_files("Files: Do not touch tests/y.py\nEdit tools/z"), ["tools/z"])
B16 = ("Plan: rewrite one bullet. Files: modules/a/README.md, modules/b/README.md. "
       "Done when: tests/test_x.sh passes, tools/run-local-tests passes.")
chk("F16 inline Files: clause only", p.plan_files(B16), ["modules/a/README.md", "modules/b/README.md"])
chk("F17 inline clause ends at line", p.plan_files("Plan: x. Files: tools/a\nDone: tests/t.sh"), ["tools/a"])
chk("F18 no Files part: whole text", p.plan_files("Edit tools/a and tests/b.sh."), ["tests/b.sh", "tools/a"])
chk("F19 line-start Files: wins over inline", p.plan_files("Files: tools/a\nNote Files: tools/b."), ["tools/a"])
B20 = ("Files: [modules/runner/start-planner-run](https://x.org/modules/runner/start-planner-run), "
       "[modules/pain/producers/ci-failing](https://x.org/modules/pain/producers/ci-failing), modules/pain/producers")
chk("F20 modules scripts kept, folder dropped", p.plan_files(B20),
    ["modules/pain/producers/ci-failing", "modules/runner/start-planner-run"])
chk("F21 extensionless modules path with no file dropped", p.plan_files("Files: modules/runner/no-such-script"), [])
sys.exit(1 if bad else 0)
PY
