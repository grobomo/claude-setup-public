#!/usr/bin/env python3
"""#4447 (part of #1728): a user key past the claim limit or older than
12 h with no card gets exactly one card through board add."""
import json
import os
import shutil
import stat
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "runner"))
import p0_step  # noqa: E402


def run(d):
    now = time.time()
    feed = os.path.join(d, "feed.jsonl")
    claims = os.path.join(d, "claims.jsonl")
    log = os.path.join(d, "board.log")
    board = os.path.join(d, "board")
    titles = os.path.join(d, "titles.txt")
    open(titles, "w").close()
    with open(board, "w") as f:
        f.write('#!/bin/sh\necho "$@" >> %s\n' % log)
    os.chmod(board, os.stat(board).st_mode | stat.S_IEXEC)
    os.environ["P0_STEP_TITLES_CMD"] = "cat " + titles
    os.environ["P0_STEP_BODY_CMD"] = "true"
    os.environ["STATE_DIR"] = d
    os.environ["GH"] = "false"
    rows = [{"kind": "delegate", "key": "dl-lim", "priority": "user",
             "title": "limit req", "t": now},
            {"kind": "delegate", "key": "dl-old", "priority": "user",
             "title": "old req", "t": now - 13 * 3600},
            {"kind": "delegate", "key": "dl-new", "priority": "user",
             "title": "new req", "t": now - 3600},
            {"kind": "delegate", "key": "dl-norm", "title": "n", "t": 1}]
    with open(feed, "w") as f:
        for r in rows:
            f.write(json.dumps(r) + "\n")
    with open(claims + ".counts", "w") as f:
        json.dump({"dl-lim": 2, "dl-norm": 2, "dl-new": 1}, f)
    fails = []

    def go():
        return p0_step.file_user_cards(feed, claims, "", now, 2, board)

    got = go()
    if sorted(got) != ["dl-lim", "dl-old"]:
        fails.append("FAIL first run filed %r" % got)
    if go():
        fails.append("FAIL second run filed again")
    try:
        lines = open(log).read().splitlines()
    except OSError:
        lines = []
    if len(lines) != 2 or not all(x.startswith("add Queued dl-")
                                  for x in lines):
        fails.append("FAIL board calls %r" % lines)
    # a key a card title names (closed or open) gets none
    os.unlink(claims + ".carded")
    open(titles, "w").write("dl-lim: limit req\n")
    if go() != ["dl-old"]:
        fails.append("FAIL titled key got a second card")
    n = len(p0_step.cardless_user_keys(feed, claims, "", now,
                                       "dl-lim dl-old", 2))
    if n != 0:
        fails.append("FAIL uncarded count %d, want 0" % n)
    # a user-flag row (the #4293 hold) is not a card: the key still gets one
    os.unlink(claims + ".carded")
    open(titles, "w").close()
    with open(feed, "a") as f:
        f.write(json.dumps({"kind": "user-flag", "key": "dl-lim",
                            "title": "dl-lim held", "claims": 2}) + "\n")
        f.write(json.dumps({"kind": "user-flag", "key": "dl-zz",
                            "title": "dl-old held", "claims": 2}) + "\n")
    # nor is any other row of the key itself (it names itself)
        f.write(json.dumps({"kind": "claim", "key": "dl-old",
                            "title": "dl-old claimed"}) + "\n")
    if sorted(go()) != ["dl-lim", "dl-old"]:
        fails.append("FAIL own row counted as a card")
    # unreadable titles: nothing filed
    os.environ["P0_STEP_TITLES_CMD"] = "false"
    os.unlink(claims + ".carded")
    if go():
        fails.append("FAIL filed with unreadable titles")
    # #4514: a key named only in a card body gets no card, no user-flag
    # row, and leaves the hold; a failed body search files nothing
    bd = os.path.join(d, "bodies.txt")
    bs = os.path.join(d, "bodysearch")
    with open(bs, "w") as f:
        f.write('#!/bin/sh\ngrep -q -- "$1" %s && echo 4466\nexit 0\n' % bd)
    os.chmod(bs, os.stat(bs).st_mode | stat.S_IEXEC)
    os.environ["P0_STEP_BODY_CMD"] = bs
    os.environ["P0_STEP_TITLES_CMD"] = "cat " + titles
    open(titles, "w").close()
    open(bd, "w").write("twin of dl-lim, see card\n")
    if os.path.exists(claims + ".carded"):
        os.unlink(claims + ".carded")
    open(log, "w").close()
    if go() != ["dl-old"]:
        fails.append("FAIL body-named key got a twin card")
    if "dl-lim" not in json.load(open(claims + ".carded")):
        fails.append("FAIL body-named key not written to carded")
    ret = claims + ".retired"
    f2 = os.path.join(d, "feed2.jsonl")
    open(f2, "w").write(json.dumps(rows[0]) + "\n")
    p0_step.pick([], f2, claims, "", 3600, now, "", 2)
    rr = p0_step.read_jsonl(ret)
    if any(r.get("key") == "dl-lim" and r.get("kind") == "user-flag"
           for r in rr):
        fails.append("FAIL body-named key still written to the hold")
    os.environ["P0_STEP_BODY_CMD"] = "false"
    os.unlink(claims + ".carded")
    os.environ["P0_STEP_BODY_CMD"] = "false"
    if go():
        fails.append("FAIL filed with a failed body search")
    os.environ["P0_STEP_BODY_CMD"] = bs
    # main(): file-cards files a card only when P0_STEP_BOARD is set; pick
    # never files one (#4488)
    import subprocess
    script = os.path.join(HERE, "..", "..", "modules", "runner", "p0_step.py")
    for want, setb, cmd in ((1, True, "file-cards"), (0, False, "file-cards"),
                            (0, True, "pick")):
        sd = os.path.join(d, "sub%d%s" % (want, cmd))
        os.mkdir(sd)
        sf, sc = os.path.join(sd, "feed.jsonl"), os.path.join(sd, "claims")
        slog = os.path.join(sd, "board.log")
        sb = os.path.join(sd, "board")
        with open(sb, "w") as f:
            f.write('#!/bin/sh\necho "$@" >> %s\n' % slog)
        os.chmod(sb, os.stat(sb).st_mode | stat.S_IEXEC)
        with open(sf, "w") as f:
            f.write(json.dumps({"kind": "delegate", "key": "dl-main",
                                "priority": "user", "title": "t",
                                "t": time.time() - 13 * 3600}) + "\n")
        env = dict(os.environ, P0_STEP_TITLES_CMD="true")
        env.pop("P0_STEP_BOARD", None)
        if setb:
            env["P0_STEP_BOARD"] = sb
        r = subprocess.run([sys.executable, script, cmd, "--workers", "w1",
                        "--feed", sf, "--claims", sc], env=env,
                       capture_output=True, check=False, timeout=60)
        if r.returncode != 0:
            fails.append("FAIL main %s exit %d" % (cmd, r.returncode))
        try:
            n = len(open(slog).read().splitlines())
        except OSError:
            n = 0
        if n != want:
            fails.append("FAIL main %s with board=%s filed %d, want %d"
                         % (cmd, setb, n, want))
    # default titles command names the board repo with -R (#4488); the
    # manager repo too when it differs; no repo: unreadable
    os.environ.pop("P0_STEP_TITLES_CMD", None)
    os.environ.pop("GH", None)
    cfg = os.path.join(d, "board.env")
    os.environ["BOARD_CONFIG"] = cfg
    for k in ("REPO", "MANAGER_REPO"):
        os.environ.pop(k, None)
    open(cfg, "w").write("REPO=o/work\n")
    c = p0_step.titles_cmds()
    if len(c) != 1 or " -R o/work " not in c[0]:
        fails.append("FAIL default titles cmd %r" % c)
    open(cfg, "w").write("REPO=o/work\nMANAGER_REPO=o/mgr\n")
    c = p0_step.titles_cmds()
    if len(c) != 2 or " -R o/mgr " not in c[1]:
        fails.append("FAIL manager repo titles cmd %r" % c)
    open(cfg, "w").write("")
    if p0_step.titles_cmds() or p0_step.titles_text() is not None:
        fails.append("FAIL no repo must mean unreadable titles")
    # a slow board: pick prints its keys at once; file-cards is
    # non-blocking against a second run (#4488)
    sd = os.path.join(d, "slow")
    os.mkdir(sd)
    sf, sc = os.path.join(sd, "feed.jsonl"), os.path.join(sd, "claims")
    sb = os.path.join(sd, "board")
    with open(sb, "w") as f:
        f.write("#!/bin/sh\nsleep 30\n")
    os.chmod(sb, os.stat(sb).st_mode | stat.S_IEXEC)
    with open(sf, "w") as f:
        f.write(json.dumps({"kind": "delegate", "key": "dl-slow",
                            "priority": "user", "title": "t",
                            "t": time.time() - 13 * 3600}) + "\n")
    env = dict(os.environ, P0_STEP_TITLES_CMD="true", P0_STEP_BOARD=sb)
    t0 = time.time()
    r = subprocess.run([sys.executable, script, "pick", "--workers", "w1",
                        "--feed", sf, "--claims", sc], env=env,
                       capture_output=True, text=True, timeout=60)
    if time.time() - t0 > 5 or "w1 dl-slow" not in r.stdout:
        fails.append("FAIL slow-board pick took %.1fs, out %r"
                     % (time.time() - t0, r.stdout))
    # the killed file-cards cannot unlink its body file: keep it inside d
    env = dict(env, TMPDIR=sd)
    fc = subprocess.Popen([sys.executable, script, "file-cards", "--feed",
                           sf, "--claims", sc], env=env,
                          stderr=subprocess.DEVNULL)
    try:
        time.sleep(1.5)
        t0 = time.time()
        r2 = subprocess.run([sys.executable, script, "file-cards", "--feed",
                             sf, "--claims", sc], env=env, timeout=10,
                            capture_output=True, text=True)
        if time.time() - t0 > 5 or "already running" not in r2.stderr:
            fails.append("FAIL second file-cards blocked: %r" % r2.stderr)
    finally:
        fc.kill()
        fc.wait()
    # #4561: a filed card carries p0-of-P under a P0, else worker-ok
    os.environ["P0_STEP_TITLES_CMD"] = "true"
    os.environ["P0_STEP_BODY_CMD"] = "true"
    for p0, want in (('{"card": 77}', "p0-of-77"), (None, "worker-ok")):
        pf = os.path.join(d, "P0")
        if p0:
            open(pf, "w").write(p0)
        elif os.path.exists(pf):
            os.unlink(pf)
        if os.path.exists(claims + ".carded"):
            os.unlink(claims + ".carded")
        open(log, "w").close()
        go()
        ls = open(log).read().splitlines()
        if not ls or not all(x.endswith("--label " + want) for x in ls):
            fails.append("FAIL label %s: board calls %r" % (want, ls))
    # #4561: relabel only the filer's open unlabeled cards, once
    st = os.path.join(d, "gh.json")
    mark = p0_step.FILED_MARK + ", part of #1728). Build it"
    json.dump([{"number": 1, "body": mark, "labels": []},
               {"number": 2, "body": mark, "labels": [{"name": "worker-ok"}]},
               {"number": 3, "body": mark,
                "labels": [{"name": "p0-of-9"}]},
               {"number": 4, "body": "other card", "labels": []}],
              open(st, "w"))
    fg = os.path.join(d, "gh")
    with open(fg, "w") as f:
        f.write("""#!%s
import json, sys
a, st = sys.argv[1:], %r
cs = json.load(open(st))
if a[:2] == ["issue", "list"]:
    print(json.dumps(cs))
elif a[:2] == ["issue", "edit"]:
    for c in cs:
        if c["number"] == int(a[2]):
            c["labels"].append({"name": a[a.index("--add-label") + 1]})
    json.dump(cs, open(st, "w"))
""" % (sys.executable, st))
    os.chmod(fg, 0o755)
    os.environ["GH"] = fg
    open(cfg, "w").write("REPO=o/work\n")
    got = p0_step.relabel_filed("worker-ok")
    labs = {c["number"]: [x["name"] for x in c["labels"]]
            for c in json.load(open(st))}
    if got != [1] or labs != {1: ["worker-ok"], 2: ["worker-ok"],
                              3: ["p0-of-9"], 4: []}:
        fails.append("FAIL relabel %r -> %r" % (got, labs))
    if p0_step.relabel_filed("worker-ok"):
        fails.append("FAIL relabel ran twice")
    os.environ["GH"] = "false"
    if p0_step.relabel_filed("worker-ok") != []:
        fails.append("FAIL relabel with failed gh")
    for x in fails:
        print(x)
    if not fails:
        print("PASS user key gets one card; others none")
    return 1 if fails else 0


d = tempfile.mkdtemp()
try:
    sys.exit(run(d))
finally:
    shutil.rmtree(d, ignore_errors=True)
