#!/usr/bin/env python3
"""test_fetch_network_drop.py: a dropped network is not an error (#679).

Safari rejects fetch() with TypeError "Load failed" on a network
drop. The list load must swallow only that, show the retry hint,
and rethrow anything else (HTTP error, bad JSON) so client-errors
still logs it. No node/browser here, so the page JS is checked as
text here; the real drop-then-recover run is network_drop() in
take-screenshots.py (CI Playwright job).
Run: python3 -I test_fetch_network_drop.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


m = re.search(r'function netfail\(e\)\{([^}]*)\}', src)
check("netfail exists", m is not None)
body = m.group(1) if m else ""
check("netfail rethrows non-TypeError", "if(!(e instanceof TypeError))throw e" in body)
check("netfail shows the retry hint", "cretry()" in body)
i = src.index("function load(fresh)")
ld = src[i:src.index("// #133", i)]
check("load() list: .catch(netfail) directly after the fetch chain, before show()",
      "return r.json()}).catch(netfail).then(function(d){if(!Array.isArray(d))return;" in ld
      and ld.index(".catch(netfail)") < ld.index("show(d)")
      and ld.count(".catch(") == 1)
check("load() show()/drop() errors are not caught after the then",
      not ld.rstrip().endswith(".catch(netfail)}"))
lb = src[src.index('fetch("api/labels")'):]
lb = lb[:lb.index("})}", lb.index("L.length<2")) + 3]
check("api/labels: TypeError-only catch right after r.json(), before the then",
      'return r.json()}).catch(function(e){if(!(e instanceof TypeError))throw e}).then(function(L){' in lb
      and "if(!L)return;" in lb and lb.count(".catch(") == 1)
check("load() answers a non-ok reply quietly (no throw; 5xx retries)",
      'if(!r.ok){if(r.status>=500){LRF=1;cretry()}return null}' in ld and "list HTTP" not in ld)
j = src.index("function cstat()")
cs = src[j:src.index("function cfold", j)]
check("cstat failure uses the same cretry hint", cs.count("cretry()})}") == 1)
check("netfail sets LRF (list load failed)", "LRF=1" in body)
check("cstat redraw puts the hint back while LRF is set", "attach();if(LRF)chint();" in cs)
check("a good list load clears LRF and the hint", "if(LRF){LRF=0;" in ld)
check("retry hint has one timer", src.count("CRT=setTimeout") == 1)
# (a returned promise is caught by its caller: gsupost -> deck.js)
# every fetch on the home page script has a catch before the next fetch
js = src[src.index('JS = r"""(function(){'):src.index('TOP_JS = r"""')]
bare = []
for k in re.finditer(r'fetch\([^)]', js):
    seg = js[k.start():k.start() + 6000]
    nxt = seg.find("fetch(", 6)
    seg = seg[:nxt] if nxt > 0 else seg
    if ".catch(" not in seg and "try{" not in js[max(0, k.start() - 40):k.start()] and not js[:k.start()].endswith("return "):
        bare.append(js[k.start():k.start() + 50])
check("no fetch left without a catch in the home page JS (%s)" % bare, not bare)
print("failed", fails)
sys.exit(1 if fails else 0)
