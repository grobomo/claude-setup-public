#!/bin/sh
# test_scan_all_repos.sh: fake repos, gitleaks and board; no
# network. Prints ok/FAIL per test; exit 1 on any failure.
set -eu
HERE=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
CACHE=$T/cache STATE_DIR=$T/state python3 -I - \
  "$HERE/scan-all-repos-for-leaks.py" <<'PY'
import contextlib, io, importlib.util as u, os, sys
s = u.spec_from_file_location("m", sys.argv[1])
m = u.module_from_spec(s); s.loader.exec_module(m)
ok = bad = 0
def t(name, cond):
    global ok, bad
    print(("ok  " if cond else "FAIL ") + name)
    ok += bool(cond); bad += not cond
REPOS = [("pub", True), ("priv", False)]
INV = {"pub", "priv"}
deny_calls = []
def fake_scan(hist, deny):
    def f(owner, cache, gl):
        def d(x):
            deny_calls.append(x); return deny
        return m.scan(owner, cache, gl,
                      repos_fn=lambda o: REPOS,
                      mirror_fn=lambda o, n, c: n,
                      hist_fn=lambda g, x: hist,
                      deny_fn=d,
                      inv_fn=lambda: INV)
    return f
cards = []
modes = []
reviews = []   # reports Haiku was asked about
comments = []  # (card, text) posted
def card(b, r):
    cards.append(r); return 7
def review(r):
    reviews.append(r); return "note"
def run(argv, sf):
    with contextlib.redirect_stdout(io.StringIO()), \
         contextlib.redirect_stderr(io.StringIO()):
        return m.main(argv, sf, card, lambda: modes, review,
                      lambda c, x: comments.append((c, x)))
t("clean -> 0", run(["O", "--card", "B"],
  fake_scan([], [])) == 0 and not cards)
t("deny-list on public only", deny_calls == ["pub"])
sf = fake_scan(["a.txt:1 rule c"], ["x.md:2 entry 1"])
t("findings -> 1", run(["O", "--card", "B"], sf) == 1)
t("one card, 3 lines", len(cards) == 1
  and len(cards[0]) == 3)
run(["O", "--card", "B"], sf)
t("same report: no 2nd card", len(cards) == 1)
run(["O", "--card", "B"], fake_scan([], []))
run(["O", "--card", "B"], sf)
t("clean resets: new card", len(cards) == 2)
modes.append("file-modes: chmod 600 'x'")
run(["O", "--card", "B"], fake_scan([], []))
t("mode finding -> card", len(cards) == 3
  and cards[2] == modes)
modes.clear()
INV = {"pub", "old"}
r = m.scan("O", "c", "g", repos_fn=lambda o: REPOS,
           mirror_fn=lambda o, n, c: n,
           hist_fn=lambda g, x: [], deny_fn=lambda x: [],
           inv_fn=lambda: INV)
t("inventory drift both ways", len(r) == 2
  and "priv" in r[0] and "old" in r[1])
import tempfile
with tempfile.NamedTemporaryFile("w", suffix=".md") as f:
    f.write("| Project | Where |\n|---|---|\n"
            "| a-b.c | x |\ntext | no |\n")
    f.flush()
    t("inventory table parsed",
      m.inventory_names(f.name) == {"a-b.c"})
# #1322: the real table lists repos only (role-agents, ux-walker are modules, no topic)
real = m.inventory_names()
t("real inventory: no module rows", not {"role-agents", "ux-walker"} & real
  and "claude-setup-public" in real)
def boom(*a):
    raise RuntimeError("x")
t("scan error -> 2", run(["O"], boom) == 2)
# #1109: Haiku first look, one comment per new card only
t("review once per new card", len(reviews) == len(cards) == 3
  and comments == [(7, "note")] * 3)
t("no --card: no review", run(["O"], sf) == 1
  and len(reviews) == 3)
cards_failed = []
with contextlib.redirect_stdout(io.StringIO()), \
     contextlib.redirect_stderr(io.StringIO()):
    os.remove(os.path.join(os.environ["CACHE"], "last-report.txt"))
    m.main(["O", "--card", "B"], sf, lambda b, r: None,
           lambda: [], review, lambda c, x: cards_failed.append(c))
t("card failed: no review, no comment", len(reviews) == 3
  and not cards_failed)
rep = ["pub: history: a.txt:1 rule c", "file-modes: chmod 600 'x'",
       "pub: deny-list: d.md:3: name: n*"]
ans = ("1 likely-false: test fixture in `tests` @someone\n"
       "junk line\n2. likely-real - loose mode\n"
       "9 likely-real: out of range\n1 likely-real: dup")
def quiet(f, *a):
    with contextlib.redirect_stdout(io.StringIO()), \
         contextlib.redirect_stderr(io.StringIO()):
        return f(*a)
c = quiet(m.review_comment, rep, lambda r: (ans, 0.001))
t("comment tagged [L4 leak-scan]",
  c.startswith("[L4 leak-scan] "))
t("parsed lines, missing -> unsure", "- 1. likely-false: test "
  "fixture in tests (at)someone" in c and "- 2. likely-real: "
  "loose mode" in c and "- 3. unsure: no answer" in c)
t("out of range and dup ignored", "out of range" not in c
  and "dup" not in c)
t("parse keeps 1..count only", set(m.parse_review(ans, 3))
  == {1, 2})
none_posted = []
with contextlib.redirect_stdout(io.StringIO()), \
     contextlib.redirect_stderr(io.StringIO()):
    m.main(["O", "--card", "B"], fake_scan(["n:1 r c"], []),
           lambda b, r: 8, lambda: [], lambda r: None,
           lambda c, x: none_posted.append(c))
t("no review text: no comment", not none_posted)
t("comment ASCII, no @", c.isascii() and "@" not in c)
t("no usable answer -> None", quiet(m.review_comment, rep,
  lambda r: ("I cannot help", 0)) is None)
def fail(r):
    raise RuntimeError("budget")
t("Haiku error -> None", quiet(m.review_comment, rep, fail)
  is None)
os.makedirs(os.environ["STATE_DIR"])
open(os.path.join(os.environ["STATE_DIR"], "STOP-ALL"), "w").close()
asked = []
t("STOP-ALL: no Haiku call", quiet(m.review_comment, rep,
  lambda r: asked.append(r)) is None and not asked)
os.remove(os.path.join(os.environ["STATE_DIR"], "STOP-ALL"))
big = [f"r: history: f:{i} x c" for i in range(150)]
sent = []
cmds_big = []
def ask_big(r):
    sent.append(m.ask_haiku(r, lambda cmd, timeout: cmds_big.append(
        cmd) or type("R", (), {
        "returncode": 0, "stderr": "", "stdout": __import__("json")
        .dumps({"result": "1 unsure: x", "total_cost_usd": 0.01})})()))
    return sent[-1]
c = quiet(m.review_comment, big, ask_big)
t("cap: 100 sent, note says of 150", c.count("\n- ") == 100
  and "\n100 r: history: f:99 " in cmds_big[0][cmds_big[0]
  .index(m.CLAUDE) + 2] and "f:100 " not in cmds_big[0][cmds_big[0]
  .index(m.CLAUDE) + 2]
  and "(first 100 of 150 findings)" in c)
cmds = []
def fake_claude(cmd, timeout):
    cmds.append(cmd)
    return type("R", (), {"returncode": 0, "stderr": "",
        "stdout": '{"is_error": true, "subtype": "error_max_budget"}'})()
try:
    m.ask_haiku(rep, fake_claude); t("is_error raises", False)
except RuntimeError:
    t("is_error raises", True)
cmd = cmds[0]
t("haiku, no tools, 1 turn, budget cap", "claude-haiku-5-5" in cmd
  and cmd[cmd.index("--tools") + 1] == ""
  and cmd[cmd.index("--max-turns") + 1] == "1"
  and "--max-budget-usd" in cmd and "--restricted" in cmd)
# #1854: the comment goes through secretary say, service voice
fake = os.path.join(os.environ["CACHE"], "fake-sec")
os.makedirs(os.environ["CACHE"], exist_ok=True)
open(fake, "w").write('#!/bin/sh\nprintf "%s|" "$@" > "$0.out"\n')
os.chmod(fake, 0o755)
os.environ["SECRETARY"] = fake; os.environ["COMMS_REPO"] = "o/r"
with contextlib.redirect_stderr(io.StringIO()):
    good = m.post_comment(7, m.TAG + " hello")
got = open(fake + ".out").read()
t("comment via secretary say --no-ask, L4 service voice, no raw gh",
  good and got == "say|--no-ask|--as|L4 service|o/r#7|hello|")
# #3706: this-host rides in the same gh call as P1
fb = os.path.join(os.environ["CACHE"], "fb")
open(fb, "w").write('#!/bin/sh\necho "card #5"\n'); os.chmod(fb, 0o755)
fgh = os.path.join(os.environ["CACHE"], "fgh")
open(fgh, "w").write('#!/bin/sh\nprintf "%s " "$@" >> "$0.out"\n')
os.chmod(fgh, 0o755)
m.GH = fgh
t("open_card -> 5", m.open_card(fb, ["a"]) == 5)
g = open(fgh + ".out").read().split()
t("P1 and this-host in one call", "--add-label" in g
  and g[g.index("--add-label") + 1] == "P1,this-host")
t("bad args -> 2", run([], sf) == 2
  and run(["O", "--card"], sf) == 2)
print(f"passed {ok}, failed {bad}")
sys.exit(1 if bad else 0)
PY
