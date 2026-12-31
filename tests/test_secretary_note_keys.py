"""#4629 (part of #1728): a done or defer note may name only a dl- key
that delegate.jsonl holds. Real key passes; dl-c? and an unknown hex
key are refused (exit 2, nothing written); no dl- token passes."""
import os, sys, tempfile, atexit, shutil, subprocess, sqlite3

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SEC = os.path.join(ROOT, "tools", "secretary")
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
ENV = dict(os.environ, STATE_DIR=T, SECRETARY_DB=os.path.join(T, "s.db"))
with open(os.path.join(T, "delegate.jsonl"), "w") as f:
    f.write('{"key": "dl-0a1b2c3d", "t": "x", "text": "x", "evidence": ""}\n')
fails = 0


def run(*a):
    p = subprocess.run([sys.executable, "-I", SEC, *a], env=ENV,
                       capture_output=True, text=True, timeout=60)
    return p.returncode, p.stdout + p.stderr


def status(iid):
    c = sqlite3.connect(ENV["SECRETARY_DB"])
    r = c.execute("SELECT status FROM items WHERE id=?", (iid,)).fetchone()[0]
    c.close()
    return r


def check(name, ok, info=""):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name, "" if ok else info)
    fails += 0 if ok else 1


for _ in range(6):
    run("add-local", "chat", "chat about #9", "hello")
rc, out = run("done", "1", "decided in dl-0a1b2c3d")
check("NK1 a real key passes", rc == 0 and status(1) == "done", out)
rc, out = run("done", "2", "see #9 and dl-c?")
check("NK2 dl-c? is refused, item open",
      rc == 2 and "dl-c?" in out and status(2) != "done", out)
rc, out = run("done", "3", "see #9 and dl-deadbeef")
check("NK3 an unknown hex key is refused, named",
      rc == 2 and "dl-deadbeef" in out and status(3) != "done", out)
rc, out = run("done", "4", "answered on #9")
check("NK4 a note with no dl- token passes", rc == 0, out)
rc, out = run("defer", "5", "later, see dl-deadbeef")
check("NK5 defer shares the rule", rc == 2 and status(5) != "deferred", out)
rc, out = run("defer", "5", "later, see dl-0a1b2c3d")
check("NK6 defer with a real key passes", rc == 0, out)
print("FAIL" if fails else "OK", f"{fails} failure(s)")
sys.exit(1 if fails else 0)
