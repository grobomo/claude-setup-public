#!/usr/bin/env python3
"""test_verify_fold.py: Verify starts folded on every load (#1110).

No node here, so the page JS is checked as text; the behaviour is
checked in a browser by take-screenshots.py (#1110 block).
Run: python3 -I test_verify_fold.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import os, sys
H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


ADD = ('(function(){var F=folds();if(F.indexOf("Verify")<0){F.push('
       '"Verify");localStorage.setItem("fold",JSON.stringify(F))}})();')
check("load adds Verify to the saved folds", ADD in src)
check("added once, at load, next to folds()",
      src.count(ADD) == 1 and src.index(ADD) < src.index("function show("))
check("only Verify is forced; others keep their saved fold",
      src.count('F.push("Verify")') == 1)
check("search shows Verify hits while folded",
      'f=F.indexOf(li.dataset.g)>=0&&!(q&&li.dataset.g=="Verify")}' in src)
check("tap toggle unchanged (still saved)",
      'if(k<0)F.push(h);else F.splice(k,1);localStorage.setItem("fold"'
      in src)
print("failed", fails)
sys.exit(1 if fails else 0)
