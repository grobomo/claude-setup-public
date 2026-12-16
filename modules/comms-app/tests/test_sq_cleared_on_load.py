#!/usr/bin/env python3
"""test_sq_cleared_on_load.py: the search box #sq is cleared on load
and on pageshow (persisted), so old text cannot hide cards (#824, #821).

Runs the page's clearsq() in node with a fake #sq holding "Idle since".
Prints PASS/FAIL and "failed N". Skips (exit 0) when node is missing.
Run: python3 -I test_sq_cleared_on_load.py
"""
import importlib.util, os, re, shutil, subprocess, tempfile
H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
src = open(os.path.join(H, "..", "serve-comms-app.py"), encoding="utf-8").read()
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


m = re.search(r"function clearsq\(\)\{.*?\}\}?\nclearsq\(\);window\.addEventListener\(\"pageshow\",function\(e\)\{if\(e\.persisted\)clearsq\(\)\}\);", src, re.S)
check("S1 page has clearsq() at load and on persisted pageshow", bool(m))
check("S2 it runs after the sq handlers are set",
      src.index('$("sq").oninput=filter;') < src.index("function clearsq()"))
node = shutil.which("node")
if m and node:
    js = ("var v='Idle since',calls=0,L={};var box={get value(){return v},set value(x){v=x}};"
          "function $(i){return box}function filter(){calls++}"
          "var window={addEventListener:function(n,f){L[n]=f}};" + m.group(0) +
          ";var a=[v,calls];v='Idle since';L.pageshow({persisted:false});var b=v;"
          "L.pageshow({persisted:true});console.log(JSON.stringify([a,b,v,calls]))")
    out = subprocess.run([node, "-e", js], capture_output=True, text=True).stdout.strip()
    check("S3 load clears it and filters once", out.startswith('[["",1]'))
    check("S4 pageshow not persisted: kept; persisted: cleared",
          out.endswith(',"Idle since","",2]'))
else:
    print("skip  S3/S4 (no node)")
print("failed %d" % fails)
raise SystemExit(1 if fails else 0)
