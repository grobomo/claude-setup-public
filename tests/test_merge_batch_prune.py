"""Tests for merge_batch_tokens.prune (#1644): old, new,
bisect-named, symlink, non-token names."""
import json
import os
import sys
import tempfile
import time

sys.path.insert(0, os.path.join(os.path.dirname(
    os.path.abspath(__file__)), "..", "tools"))
import merge_batch_tokens as mbt  # noqa: E402

fail = 0


def check(name, cond):
    global fail
    print(("ok   " if cond else "FAIL ") + name)
    fail |= not cond


with tempfile.TemporaryDirectory() as t:
    d = os.path.join(t, "merge-batch")
    os.makedirs(d)
    now = time.time()
    old = now - 25 * 3600

    def mk(name, mtime):
        p = os.path.join(d, name)
        with open(p, "w") as f:
            f.write("{}")
        os.utime(p, (mtime, mtime))
        return p

    mk("aaaaaaaaaaaa.json", old)          # old -> removed
    mk("bbbbbbbbbbbb.json", now - 3600)   # new -> kept
    keep = mk("cccccccccccc.json", old)   # bisect token -> kept
    mk("STOP", old)
    mk("PRIORITY", old)
    mk("notatoken.json", old)
    mk("dddddddddddd.json.123.tmp", old)
    with open(os.path.join(d, "bisect.json"), "w") as f:
        json.dump({"token": keep}, f)
    os.utime(os.path.join(d, "bisect.json"), (old, old))
    target = os.path.join(t, "outside.json")
    mk("eeeeeeeeeeee.json", old)
    os.rename(os.path.join(d, "eeeeeeeeeeee.json"), target)
    os.symlink(target, os.path.join(d, "ffffffffffff.json"))
    os.utime(os.path.join(d, "ffffffffffff.json"), (old, old),
             follow_symlinks=False)

    gone = mbt.prune(t, now)
    left = set(os.listdir(d))
    check("old token removed", gone == ["aaaaaaaaaaaa.json"])
    check("new token kept", "bbbbbbbbbbbb.json" in left)
    check("bisect-named token kept", "cccccccccccc.json" in left)
    check("STOP, PRIORITY, bisect.json kept",
          {"STOP", "PRIORITY", "bisect.json"} <= left)
    check("non-token names kept", {"notatoken.json",
          "dddddddddddd.json.123.tmp"} <= left)
    check("symlink kept", os.path.islink(
        os.path.join(d, "ffffffffffff.json")))
    check("symlink target untouched", os.path.exists(target))
    check("missing dir is a no-op",
          mbt.prune(os.path.join(t, "none"), now) == [])

src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
           "..", "tools", "build-merge-batch")).read()
check("build-merge-batch calls prune",
      "merge_batch_tokens.prune(" in src)

sys.exit(1 if fail else 0)
