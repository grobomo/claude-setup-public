#!/usr/bin/env python3
"""test_plain_words.py: plain words in Stats and Activity (#1011).

Every audit action word the app writes has a plain label; the Stats
headers carry no bare jargon; the IP column is marked so the narrow
CSS hides it. Run: python3 -I test_plain_words.py
Prints PASS/FAIL and "failed N".
"""
import atexit, shutil
import importlib.util, os, re, sys, tempfile


def _tmp():
    """A temp folder removed when the test ends (#1020)."""
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    return d


H = os.path.dirname(os.path.abspath(__file__))
os.environ.update(STATE_DIR=_tmp())
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


src = open(os.path.join(H, "..", "serve-comms-app.py"), encoding="utf-8").read()
# every literal action word passed to self.audit( must have a label
words = set(re.findall(r'self\.audit\("([a-z0-9 -]+?)"', src))
words |= {"react", "unreact", "pin", "unpin", "login ok"}
for w in sorted(words):
    x = w + "x" if w.endswith(" ") else w  # a prefix word: dynamic tail
    check("label for %r" % w, app.action_words(x) != x)
check("feedread", app.action_words("feedread") == "Read an update")
check("unreact", app.action_words("unreact") == "Removed a reaction")
check("prefix word", app.action_words("prio P2") == "Set priority P2")
check("unknown stays raw", app.action_words("zzz") == "zzz")
check("no jargon in any label", not [v for v in app.ACTION_WORDS.values()
      if re.search(r"feedread|unreact|queue-order|gsu", v)])
st = app.stats_page()
heads = re.findall(r"<th>(.*?)</th>", st[st.index('id="stab"'):])
check("stats headers plain", heads == ["Day", "Total min", "In app min", "Admin min", "Admin runs", "Taps"])
check("no old jargon headers", not re.search(r"<th>(app|gsu|runs|acts)</th>", st))
ap = app.activity_page()
check("activity ip column marked", ap.count('class="ip"') >= 1 and "<th>from</th>" not in ap)
check("narrow css hides the address", "@media(max-width:600px){#atab .ip{display:none}}" in app.CSS)
print("failed %d" % fails)
sys.exit(1 if fails else 0)
