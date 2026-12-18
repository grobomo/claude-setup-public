#!/usr/bin/env python3
"""test_screenshots_no_systemd.py: the browser check does not need
systemd-run (#867). The link summary ("line one" under a link, 10 s
wait in take-screenshots.py) runs the summarizer under SCOPE_CMD,
default `systemd-run --user --scope`. The browser image has no
systemd-run, so the app answered 502 and light and dark both failed.
take-screenshots.sh must export SCOPE_CMD empty.
Run: python3 -I test_screenshots_no_systemd.py  (PASS/FAIL, "failed N")
"""
import atexit, shutil
import importlib.util, os, re, subprocess, sys, tempfile


def _tmp():
    """A temp folder removed when the test ends (#1020)."""
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    return d


H = os.path.dirname(os.path.abspath(__file__))
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


sh = open(os.path.join(H, "take-screenshots.sh")).read()
# the harness exports SCOPE_CMD empty (before the server starts)
m = re.search(r"^export SCOPE_CMD=(\S*)\s*$", sh, re.M)
check("harness exports SCOPE_CMD empty", bool(m) and m.group(1) == "")
check("export comes before the server starts",
      bool(m) and m.start() < sh.index("serve-comms-app.py"))

# behaviour: the app's lookup() with the harness env and a fake
# summarizer answers 200; with the app default and no systemd-run on
# PATH it answers 502 (the bug this test guards).
T = _tmp()
fake = os.path.join(T, "lookup")
open(fake, "w").write("#!/bin/sh\necho 'raw screen: clean'\n"
    "echo '<untrusted-data source=\"u\" id=\"k\" screen=\"clean\">'\n"
    "echo a; echo b; echo c; echo '- line one'\n"
    "echo '</untrusted-data id=\"k\">'\n")
os.chmod(fake, 0o755)
code = ("import importlib.util,sys,json;"
        "sp=importlib.util.spec_from_file_location('app',%r);"
        "a=importlib.util.module_from_spec(sp);sp.loader.exec_module(a);"
        "c,r=a.lookup('https://example.com/a');print(c,json.dumps(r))"
        % os.path.join(H, "..", "serve-comms-app.py"))


def run(env_extra):
    env = {"PATH": "/usr/bin:/bin", "LOOKUP_BIN": fake, "STATE_DIR": T,
           "HOME": T}
    env.update(env_extra)
    return subprocess.run([sys.executable, "-I", "-c", code], env=env,
                          capture_output=True, text=True).stdout
# harness value: what take-screenshots.sh exports
good = run({"SCOPE_CMD": m.group(1) if m else "x"})
check("empty SCOPE_CMD: summary 200, line one", good.startswith("200") and "line one" in good)
# default (unset) with a PATH that holds no systemd-run (PATH is just
# the temp dir T, so the result never depends on the host)
# #1289: a saved summary would answer 200, so use an empty state dir
os.makedirs(T + "/s2", exist_ok=True)
bad = run({"PATH": T, "STATE_DIR": T + "/s2"})
check("default SCOPE_CMD without systemd-run: 502 (the bug)",
      bad.startswith("502"))
print("failed %d" % fails)
sys.exit(1 if fails else 0)
