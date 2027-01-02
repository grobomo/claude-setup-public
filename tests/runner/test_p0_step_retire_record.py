#!/usr/bin/env python3
"""A retired delegate key leaves a record and a user key never retires
(dl-f956ce9d, part of #1728)."""
import importlib.machinery
import importlib.util
import json
import os
import shutil
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "runner"))
import p0_step  # noqa: E402


def load_alarm():
    p = os.path.join(HERE, "..", "..", "tools", "worker-alarm")
    ld = importlib.machinery.SourceFileLoader("worker_alarm", p)
    spec = importlib.util.spec_from_loader("worker_alarm", ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


def rows(path):
    try:
        with open(path) as f:
            return [json.loads(x) for x in f if x.strip()]
    except OSError:
        return []


def main():
    d = tempfile.mkdtemp()
    try:
        return run(d)
    finally:
        shutil.rmtree(d, ignore_errors=True)


def run(d):
    feed = os.path.join(d, "feed.jsonl")
    claims = os.path.join(d, "claims.jsonl")
    ret = claims + ".retired"
    now = time.time()
    with open(feed, "w") as f:
        f.write(json.dumps({"kind": "delegate", "key": "dl-norm"}) + "\n")
        f.write(json.dumps({"kind": "delegate", "key": "dl-user",
                            "priority": "user"}) + "\n")
    fails = []
    # (a) 2 claims each, lease expired between rounds
    for i in range(2):
        got = p0_step.pick(["w1", "w2"], feed, claims, "", 100,
                           now + i * 1000)
        if sorted(k for _, k in got) != ["dl-norm", "dl-user"]:
            fails.append("FAIL (a) round %d got %r" % (i, got))
    if rows(ret):
        fails.append("FAIL (a) record written before the limit: %r" % rows(ret))
    # (b) third round: normal key retired with a record, user key offered
    t3 = now + 2000
    got = p0_step.pick(["w1", "w2"], feed, claims, "", 100, t3)
    if got:
        fails.append("FAIL (b) got %r, want nothing (#4293)" % (got,))
    r = rows(ret)
    norm = [x for x in r if x["key"] == "dl-norm" and x["kind"] == "retired"]
    user = [x for x in r if x["key"] == "dl-user"]
    if len(norm) != 1 or norm[0]["claims"] != 2:
        fails.append("FAIL (b) no retire row for dl-norm: %r" % (r,))
    if not user or any(x["kind"] == "retired" for x in user):
        fails.append("FAIL (b) user key retired or no escalation row: %r" % (r,))
    # (c) the same state again adds no second retire row
    p0_step.pick(["w1"], feed, claims, "", 100, t3 + 1000)
    n = [x for x in rows(ret) if x["key"] == "dl-norm"]
    if len(n) != 1:
        fails.append("FAIL (c) retire row repeated: %r" % (n,))
    # (d) read-only free writes no record
    os.remove(ret)
    p0_step.pick([], feed, claims, "", 100, t3 + 5000, write=False)
    if rows(ret):
        fails.append("FAIL (d) free wrote a record")
    # (e) worker-alarm shows the record, and an old one too (#4741: no age window)
    p0_step.pick(["w1"], feed, claims, "", 100, t3 + 6000)
    wa = load_alarm()
    os.environ["P0_STEP_RETIRED"] = ret
    os.environ["ALARM_RETIRED_TITLES_CMD"] = "true"  # no network
    os.environ["ALARM_RETIRED_MAINLOG_CMD"] = "true"
    a = wa.retired_keys(t3 + 6000)
    txt = a.get("flow:retiredkey", (0, ""))[1]
    if "dl-norm" not in txt or "RETIRED-KEY" not in txt:
        fails.append("FAIL (e) alarm %r" % (a,))
    if not wa.retired_keys(t3 + 6000 + 49 * 3600):
        fails.append("FAIL (e) old unnamed record left the alarm")
    os.environ["P0_STEP_RETIRED"] = os.path.join(d, "none")
    if wa.retired_keys(t3):
        fails.append("FAIL (e) alarm without a file")
    for x in fails:
        print(x)
    if not fails:
        print("PASS p0_step retire record + user key + alarm")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
