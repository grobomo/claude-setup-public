#!/usr/bin/env python3
"""test_test_font.py: the browser check forces ONE shipped font (#1033).
CI (Ubuntu) and the local check (the #187 image) have different
'sans-serif' fonts, so layout checks passed locally and failed in CI.
take-screenshots.py injects tests/fonts/DejaVuSans*.ttf as TestSans.
No browser needed: checks the font files (pinned hash), the injected
script, the opt-out, and that the report is wired in.
Run: python3 -I test_test_font.py  (PASS/FAIL, "failed N")
"""
import ast, hashlib, os, sys

H = os.path.dirname(os.path.abspath(__file__))
SRC = open(os.path.join(H, "take-screenshots.py")).read()
fails = 0


def check(name, ok):
    global fails
    print(("PASS " if ok else "FAIL ") + name)
    fails += 0 if ok else 1


PIN = {  # DejaVu fonts 2.37 (release tarball sha256 in wiki/inventory)
    "DejaVuSans.ttf": "7da195a74c55bef988d0d48f9508bd5d849425c1770dba5d7bfc6ce9ed848954",
    "DejaVuSans-Bold.ttf": "e6476c1b80502924294eed40894c5b18e06c181444ca953e5334262df9c27724",
}
for fn, h in PIN.items():
    p = os.path.join(H, "fonts", fn)
    got = hashlib.sha256(open(p, "rb").read()).hexdigest() if os.path.exists(p) else ""
    check("font file %s has the pinned hash" % fn, got == h)
check("font license shipped", os.path.exists(os.path.join(H, "fonts", "LICENSE-DejaVu.txt")))

# Run only test_font_faces/_script (the file itself runs a browser on import).
tree = ast.parse(SRC)
fn = [n for n in tree.body if isinstance(n, ast.FunctionDef)
      and n.name in ("test_font_faces", "test_font_script")]
ns = {"os": os, "FONT_DIR": os.path.join(H, "fonts"), "json": __import__("json")}
exec(compile(ast.Module(fn, []), "x", "exec"), ns)
os.environ.pop("TEST_NATIVE_FONT", None)
js = ns["test_font_script"]()
check("script defines TestSans from a data: URI",
      "font-family:TestSans" in js and "data:font/ttf;base64," in js)
check("script has regular and bold", "font-weight:400" in js and "font-weight:700" in js)
check("script forces the font with !important", "!important" in js)
os.environ["TEST_NATIVE_FONT"] = "1"
check("TEST_NATIVE_FONT=1 turns it off", ns["test_font_script"]() == "")
check("every context gets the script", "c.add_init_script(_fontjs)" in SRC)
check("the font is forced only if the report says so",
      'test_font_script() if report_fonts(browser) else ""' in SRC)
check("report skips forcing when widths match",
      "abs(native - forced) > 0.5" in SRC)
check("native width is probed in the app, not on a blank page",
      'pg.goto(base + "/")\n    native = pg.evaluate' in SRC)
check("report prints the font line", 'print("font: ' in SRC)
print("failed %d" % fails)
sys.exit(1 if fails else 0)
