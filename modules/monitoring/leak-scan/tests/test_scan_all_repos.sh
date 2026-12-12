#!/bin/sh
# test_scan_all_repos.sh: fake repos, gitleaks and board; no
# network. Prints ok/FAIL per test; exit 1 on any failure.
set -eu
HERE=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
CACHE=$T/cache python3 -I - \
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
def card(b, r):
    cards.append(r); return True
def run(argv, sf):
    with contextlib.redirect_stdout(io.StringIO()), \
         contextlib.redirect_stderr(io.StringIO()):
        return m.main(argv, sf, card, lambda: modes)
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
def boom(*a):
    raise RuntimeError("x")
t("scan error -> 2", run(["O"], boom) == 2)
t("bad args -> 2", run([], sf) == 2
  and run(["O", "--card"], sf) == 2)
print(f"passed {ok}, failed {bad}")
sys.exit(1 if bad else 0)
PY
