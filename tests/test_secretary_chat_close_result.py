"""#4416 (part of #1728): a local chat item never closes done without
a result the user can see: the note must name #N, card #N or a dl-
key. Blank and bare-text closes are refused; '#N' passes."""
import importlib.machinery, importlib.util, os
import sys, tempfile, atexit, shutil, subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SEC = os.path.join(ROOT, "tools", "secretary")
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
ENV = dict(os.environ, STATE_DIR=T, SECRETARY_DB=os.path.join(T, "s.db"))
fails = 0


def run(*a):
    p = subprocess.run([sys.executable, "-I", SEC, *a], env=ENV,
                       capture_output=True, text=True, timeout=60)
    return p.returncode, p.stdout + p.stderr


def check(name, ok, info=""):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name, "" if ok else info)
    fails += 0 if ok else 1


def note(iid):
    import sqlite3
    c = sqlite3.connect(ENV["SECRETARY_DB"])
    r = c.execute("SELECT status, note FROM items WHERE id=?",
                  (iid,)).fetchone()
    c.close()
    return r


with open(os.path.join(T, "delegate.jsonl"), "w") as f:  # #4629: the key must exist
    f.write('{"key": "dl-02358a75", "t": "x", "text": "x", "evidence": ""}\n')
for _ in range(5):
    run("add-local", "chat", "chat about #9", "hello")
rc, out = run("done", "1")
check("CR1 blank done on a chat item is refused (exit 2)",
      rc == 2 and note(1)[0] != "done", out)
check("CR2 the refusal names the close form with #9",
      'done 1 "answered on #9"' in out, out)
rc, out = run("done", "1", "fixed it")
check("CR3 done with text but no #N is refused",
      rc == 2 and note(1)[0] != "done", out)
rc, out = run("done", "2", "answered on #9")
check("CR4 done naming #9 closes, note kept",
      rc == 0 and note(2) == ("done", "answered on #9"), out)
rc, out = run("done", "3", "card #4416 opened")
check("CR5 done naming card #N closes", rc == 0, out)
rc, out = run("done", "4", "decided in dl-02358a75")
check("CR6 done naming a dl- key closes", rc == 0, out)
rc, out = run("done", "5", "dl-xyz and no number")
check("CR7 a malformed dl- key is refused", rc == 2, out)
print("FAIL" if fails else "OK", f"{fails} failure(s)")
sys.exit(1 if fails else 0)
