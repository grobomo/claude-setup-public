#!/bin/bash
# #4036: remote start sends EFFORT only to a host whose worker-ctl
# caps line lists it. The fake ssh runs the real worker-ctl main()
# (allowlist and sudo patched out); OLD=1 makes it an older copy: no
# caps verb, start takes two tokens. Offline. D=dir tests a tree.
# shellcheck disable=SC2016  # stub bodies expand when they run
D=${D:-$(cd "$(dirname "$0")/.." && pwd)}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/st"
cat >"$T/bin/fakessh" <<'EOF'
#!/usr/bin/python3 -I
import importlib.machinery as m, importlib.util as u, os, sys
T = os.environ["T"]
open(T + "/ssh.log", "a").write(sys.argv[-1] + "\n")
l = m.SourceFileLoader("ctl", os.environ["D"] + "/modules/remote-workers/worker-ctl")
ctl = u.module_from_spec(u.spec_from_loader("ctl", l)); l.exec_module(ctl)
ctl.allowed = lambda: ["w5"]
ctl.check_user = lambda x, n: None
ctl.launch = lambda user, args, data=None, timeout=60: print("4242 777") or 0
if os.path.exists(T + "/old"):
    ctl.VERBS["start"] = (2,)
    del ctl.VERBS["caps"]
os.environ["SSH_ORIGINAL_COMMAND"] = sys.argv[-1]
sys.exit(ctl.main())
EOF
printf '#!/bin/bash\necho PROMPT\n' >"$T/bin/start"
printf '#!/bin/bash\necho "$*" >>"$T/board.log"; echo "#9"\n' >"$T/bin/board"
chmod +x "$T/bin/"*
export D T STATE_DIR=$T/st ROUTE_SSH=$T/bin/fakessh
export ROUTE_START_CMD=$T/bin/start ROUTE_BOARD_CMD=$T/bin/board
unset ROUTE_EFFORT  # the default: low
OUT=$(python3 -I - <<'PY' 2>&1
import importlib.machinery as m, importlib.util as u, os, io, contextlib
D, T = os.environ["D"], os.environ["T"]
l = m.SourceFileLoader("ro", os.path.join(D, "tools/route-cards-to-workers"))
ro = u.module_from_spec(u.spec_from_loader("ro", l)); l.exec_module(ro)
def res(n, ok, extra=""):
    print(("PASS " if ok else "FAIL ") + n + (f" ({extra})" if extra and not ok else ""))
def router():
    r = ro.Router.__new__(ro.Router)
    r.dry, r.host, r.caps, r.bad_cmd, r.card_by_num = False, {"w5": "h1"}, {}, set(), {}
    return r
def sent():
    p = T + "/ssh.log"
    s = open(p).read().splitlines() if os.path.exists(p) else []
    open(p, "w").close()
    return s
def board():
    p = T + "/board.log"
    return open(p).read().splitlines() if os.path.exists(p) else []
lc = m.SourceFileLoader("ctl", os.path.join(D, "modules/remote-workers/worker-ctl"))
ctl = u.module_from_spec(u.spec_from_loader("ctl", lc)); lc.exec_module(ctl)
ctl.allowed, ctl.check_user = (lambda: ["w5"]), (lambda x, n: None)
forms = [" ".join({"USER": "w5", "CARD": "7", "[EFFORT]": "low"}.get(t, t) for t in c.split())
         for c in ctl.CAPS]
res("each CAPS form parses", all(ctl.parse(f)[1] == f.split()[1:] for f in forms), forms)
q = io.StringIO()
r = router()
with contextlib.redirect_stdout(q):
    pid = list(r.launch("w5", "7"))
s = sent()
res("main worker-ctl: start W N low", "start w5 7 low" in s and pid == [4242, 777], s)
res("main worker-ctl: caps asked, no card", "caps" in s and not board(), s)
with contextlib.redirect_stdout(q):
    r.launch("w5", "8")
res("caps asked once per host", sent().count("caps") == 0)
open(T + "/old", "w").close()
r = router()
with contextlib.redirect_stdout(q):
    pid = list(r.launch("w5", "7"))
s = sent()
res("old worker-ctl: start W N, run starts", "start w5 7" in s and pid == [4242, 777], s)
res("old worker-ctl: no EFFORT sent", not any(x.startswith("start w5 7 ") for x in s), s)
b = board()
res("bad command opens one manager card", len(b) == 1 and "refuses caps" in b[0] and "--manager" in b[0] and "P0" not in b[0].split("(bad command)")[-1], b)
res("bad command writes a log line", "h1: worker-ctl answered bad command to caps" in q.getvalue())
r.caps = {}  # ask again in the same run: second bad command answer
with contextlib.redirect_stdout(q):
    r.launch("w5", "8")
res("second answer same run: no second card", len(board()) == 1, board())
r2 = router()  # next run: the card is open on the board
r2.card_by_num = {9: {"number": 9, "state": "OPEN", "title": "worker-ctl on h1 refuses caps (bad command)"}}
with contextlib.redirect_stdout(q):
    r2.launch("w5", "9")
res("second answer next run: title check, no card", len(board()) == 1, board())
PY
)
echo "$OUT"
! grep -q '^FAIL' <<<"$OUT" && grep -q '^PASS' <<<"$OUT"
