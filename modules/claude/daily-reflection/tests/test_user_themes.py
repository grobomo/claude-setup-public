#!/usr/bin/python3 -I
"""#4994: collect-user-words and user_themes. Made-up fixture text only."""
import atexit, datetime, importlib.util, json, os, shutil, tempfile

D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
fails = 0


def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond


def load(name, f):
    s = importlib.util.spec_from_file_location(
        name, os.environ.get("UT_DIR", D) + "/" + f)
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


cw = load("cw", "collect-user-words.py")
ut = load("ut", "user_themes.py")
NOW = datetime.datetime(2027, 1, 10, 12, 0)


def wr(name, rows):
    with open(os.path.join(T, name), "w") as f:
        f.writelines(json.dumps(r) + "\n" for r in rows)


wr("direct-chats.jsonl", [
    {"at": "2027-01-09T10:00:00", "q": "> quoted old line\nplease automate the widget"},
    {"at": "2027-01-08T10:00:00", "q": "```\npasted log\n```"},
    {"at": "2027-01-07T10:00:00", "q": "automate widgets again"},
    {"at": "2026-12-01T10:00:00", "q": "too old"}])
wr("user-sentiment.jsonl", [
    {"time": "2027-01-06T09:00:00", "source": "chat:x:1", "score": "pain", "quote": "stop compacting"},
    {"time": "2027-01-06T09:30:00", "source": "chat:x:2", "score": "neutral", "quote": "fine"}])
BOT = json.dumps({"at": "2027-01-09T11:00:00Z", "q": "bot text", "u": "some-bot", "url": "u1"})
ME = json.dumps({"at": "2027-01-09T12:00:00Z", "q": "user comment", "u": "the-user", "url": "u2"})


class R:
    returncode = 0
    stdout = BOT + "\n" + ME + "\n"


rows = cw.collect(14, now=NOW, state=T, repos=["o/r"], login="the-user",
                  runner=lambda c: R())
texts = [r["text"] for r in rows]
check("quoted line dropped, rest kept", "please automate the widget" in texts)
check("fenced block dropped", not any("pasted" in t for t in texts))
check("old row dropped", "too old" not in texts)
check("bot comment dropped", "bot text" not in texts)
check("user comment kept with source",
      any(r["text"] == "user comment" and r["source"] == "comment:u2" for r in rows))
check("pain correction kept, neutral not",
      "stop compacting" in texts and "fine" not in texts)
check("no login: no comments", not any(
    r["source"].startswith("comment") for r in cw.collect(
        14, now=NOW, state=T, repos=["o/r"], login="", runner=lambda c: R())))
check("ids are 1..n in time order",
      [r["id"] for r in rows] == list(range(1, len(rows) + 1)))

ids = {r["text"]: r["id"] for r in rows}
a, b = ids["please automate the widget"], ids["automate widgets again"]
c = ids["stop compacting"]
asks = []


def ask(p):
    asks.append(p)
    if p.startswith("Group"):
        def idof(t):  # ids differ per run: find them in the prompt
            return [int(l.split()[0]) for l in p.splitlines()
                    if l.rstrip().endswith(t)][:1]
        return json.dumps([
            {"name": "automation", "ids": idof("automate the widget")
             + idof("automate widgets again")},
            {"name": "compaction", "ids": idof("stop compacting")},
            {"name": "oneoff", "ids": idof("user comment")}])
    if "Files in" in p:
        return json.dumps([
            {"name": "automation", "covered": True, "rule_date": "2027-01-01",
             "rule": "CLAUDE.md line 9", "enforcer": "none"},
            {"name": "compaction", "covered": False}])
    return json.dumps([{"name": "automation", "keep": True},
                       {"name": "compaction", "keep": False}])


th = ut.cluster(rows, ask)
check("2 days counts, 1 correction counts, 1 plain row does not",
      [t["name"] for t in th] == ["automation", "compaction"])
ut.diff(th, ask, T)
check("covered + asked after rule date = repeated",
      th[0]["verdict"] == "covered-but-repeated")
check("no rule = missing", th[1]["verdict"] == "missing")
th[0]["rule_date"] = "2027-02-01"
check("quotes are verbatim from rows", all(
    q.split(': "', 1)[1][:-1] in " ".join(texts) for q in ut.quotes(th[0])))
keep = ut.skeptic(th, ask)
check("skeptic drops a rejected proposal", [t["name"] for t in keep] == ["automation"])
check("bad skeptic reply keeps none", ut.skeptic(th, lambda p: "junk") == [])


class B:
    def __init__(s):
        s.calls = []

    def __call__(s, cmd):
        s.calls.append(cmd)
        r = R()
        r.stdout = "added: #%d x" % len(s.calls)
        return r


bd = B()
many = [dict(th[0], name="t%d" % i) for i in range(5)]
f = os.path.join(T, "filed.tsv")
lines = ut.file_cards(many, "2027-01-10", "board", bd, f)
check("at most 3 cards", len(lines) == 3 and len(bd.calls) == 3)
check("cards carry --manager and a quote",
      "--manager" in bd.calls[0] and "please automate" in bd.calls[0][4])
lines = ut.file_cards(many[:2], "2027-01-11", "board", bd, f)
check("a theme filed this week is not filed again", len(lines) == 0)
tb = ut.table(th, NOW)
check("table has this/last week counts", "| automation | 2 | 0 |" in tb
      and "covered-but-repeated" in tb)

cm = os.path.join(T, "CLAUDE.md")
open(cm, "w").write("\n".join(["- Never do x (2026-12-01)", "- Never do y"]
                              + ["l"] * 201))
mem = os.path.join(T, "mem")
os.makedirs(mem)
open(os.path.join(mem, "MEMORY.md"), "w").write("x\n" * 201)
open(os.path.join(mem, "a.md"), "w").write("no enforcer named")
open(os.path.join(mem, "b.md"), "w").write("Enforced by: hook")
h = ut.hygiene(cm, mem)
check("hygiene: long CLAUDE.md", "CLAUDE.md 203 lines" in h)
check("hygiene: undated rule line 2", "no date: lines 2" in h)
check("hygiene: MEMORY.md over 200 lines", "MEMORY.md 201 lines" in h)
check("hygiene: note without enforcer", "a.md" in h and "b.md" not in h)

out = os.path.join(T, "out")
os.makedirs(out)
st = os.path.join(T, "state")
os.makedirs(st)
bd = B()
MON = datetime.datetime(2027, 1, 11, 12, 0)
ut.run(out, MON, ask, bd, "board", cm, mem, st, collector_kw={"state": T})
t = open(out + "/themes.md").read()
check("run writes the theme table", "| automation |" in t)
check("Monday run has the hygiene section", "Rule files hygiene" in t)
ut.run(out, NOW, ask, bd, "board", cm, mem, st, collector_kw={"state": T})
check("other days have no hygiene section",
      "Rule files hygiene" not in open(out + "/themes.md").read())
print("fails", fails)
raise SystemExit(1 if fails else 0)
