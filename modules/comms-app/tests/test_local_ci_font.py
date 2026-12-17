#!/usr/bin/env python3
"""test_local_ci_font.py: the local browser check draws CI's font (#1033).

No browser here (#694), so this checks the parts that decide the font:
1. run-in-browser-image.sh (local only, CI never runs it) points
   fontconfig at the shipped Liberation Sans before Chromium starts.
2. The shipped files are the pinned ones (fonts/SHA256SUMS).
3. The probe text in the shipped Regular face is CI_FONT_WIDTH wide
   (glyph advances from the font file, as Chrome lays it out unkerned).
4. font_verdict: a mismatch FAILs locally, only warns in CI.
Run: python3 -I test_local_ci_font.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import ast, hashlib, os, struct, subprocess, sys, tempfile
H = os.path.dirname(os.path.abspath(__file__))
FONTS = os.path.join(H, "fonts")
SHOTS = open(os.path.join(H, "take-screenshots.py")).read()
fails = 0


def check(name, ok, extra=""):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name + (" " + extra if extra and not ok else ""))
    fails += 0 if ok else 1


def defs(*names):
    """The named top-level assignments and functions of take-screenshots.py
    (it runs a browser on import, so it cannot be imported)."""
    tree = ast.parse(SHOTS)
    keep = [n for n in tree.body
            if (isinstance(n, ast.FunctionDef) and n.name in names) or
            (isinstance(n, ast.Assign) and any(getattr(t, "id", None) in names
                                                for t in n.targets))]
    g = {}
    exec(compile(ast.Module(body=keep, type_ignores=[]), "shots", "exec"), g)
    return g


def probe_width(path, text, px):
    """Sum of the glyph advances (cmap format 4 + hmtx) in px."""
    d = open(path, "rb").read()
    t = {}
    for i in range(struct.unpack(">H", d[4:6])[0]):
        tag, _, off, _ = struct.unpack(">4sIII", d[12 + 16 * i:28 + 16 * i])
        t[tag] = off
    upem = struct.unpack(">H", d[t[b"head"] + 18:t[b"head"] + 20])[0]
    nhm = struct.unpack(">H", d[t[b"hhea"] + 34:t[b"hhea"] + 36])[0]
    c, sub = t[b"cmap"], None
    for i in range(struct.unpack(">H", d[c + 2:c + 4])[0]):
        pid, eid, o = struct.unpack(">HHI", d[c + 4 + 8 * i:c + 12 + 8 * i])
        if (pid, eid) in ((3, 1), (0, 3)) and struct.unpack(">H", d[c + o:c + o + 2])[0] == 4:
            sub = c + o
    seg = struct.unpack(">H", d[sub + 6:sub + 8])[0] // 2
    arr = lambda off, fmt: struct.unpack(">%d%s" % (seg, fmt), d[off:off + 2 * seg])
    end = arr(sub + 14, "H")
    b = sub + 16 + 2 * seg
    start, delta, ro = arr(b, "H"), arr(b + 2 * seg, "h"), b + 4 * seg
    rng = arr(ro, "H")

    def gid(ch):
        for i in range(seg):
            if start[i] <= ch <= end[i]:
                if rng[i] == 0:
                    return (ch + delta[i]) & 0xFFFF
                a = ro + 2 * i + rng[i] + 2 * (ch - start[i])
                g = struct.unpack(">H", d[a:a + 2])[0]
                return (g + delta[i]) & 0xFFFF if g else 0
        return 0

    def adv(g):
        g = min(g, nhm - 1)
        return struct.unpack(">H", d[t[b"hmtx"] + 4 * g:t[b"hmtx"] + 4 * g + 2])[0]
    return sum(adv(gid(ord(ch))) for ch in text) * px / upem


# 1. The start script writes the fontconfig file and exports it.
with tempfile.TemporaryDirectory() as tmp:
    bindir = os.path.join(tmp, "bin")
    os.mkdir(bindir)
    for name, body in (("chrome", "echo \"$FONTCONFIG_FILE\" > %s/chrome.env\n"
                        "cp \"$FONTCONFIG_FILE\" %s/seen.conf\nsleep 5\n" % (tmp, tmp)),
                       ("curl", "[ -e %s/seen.conf ]\n" % tmp),  # ready once Chromium saw it
                       ("shots.py", None)):
        p = os.path.join(bindir, name)
        with open(p, "w") as f:
            f.write("import os,sys\nopen(%r,'w').write(os.environ.get('FONTCONFIG_FILE',''))\n"
                    % os.path.join(tmp, "py.env") if body is None else "#!/bin/sh\n" + body)
        os.chmod(p, 0o755)
    env = dict(os.environ, CHROME=os.path.join(bindir, "chrome"),
               SHOTS_PY=os.path.join(bindir, "shots.py"),
               PATH=bindir + os.pathsep + os.environ.get("PATH", ""))
    r = subprocess.run(["sh", os.path.join(H, "run-in-browser-image.sh"), "http://x", tmp],
                       env=env, capture_output=True, text=True, timeout=60)
    check("1a start script exits 0", r.returncode == 0, r.stderr[-300:])
    seen = open(os.path.join(tmp, "seen.conf")).read() if os.path.exists(
        os.path.join(tmp, "seen.conf")) else ""
    check("1b Chromium starts with FONTCONFIG_FILE set", seen != "")
    check("1c keeps the system config",
          '<include ignore_missing="yes">/etc/fonts/fonts.conf</include>' in seen)
    check("1d adds the shipped fonts dir", "<dir>%s</dir>" % FONTS in seen, seen)
    sans = seen.split("<family>sans-serif</family>", 1)[-1].split("</alias>")[0]
    check("1e sans-serif prefers Liberation Sans",
          "<prefer><family>Liberation Sans</family></prefer>" in sans)
    check("1f font cache in the throwaway profile dir, not the read-only /src",
          "<cachedir>%s" % os.path.dirname(open(os.path.join(tmp, "chrome.env")).read().strip())
          in seen)
    check("1g the conf file is removed with the profile at exit",
          not os.path.exists(open(os.path.join(tmp, "chrome.env")).read().strip()))
    try:
        ok = subprocess.run(["xmllint", "--noout", "-"], input=seen, text=True,
                            capture_output=True).returncode == 0
        check("1h conf is well-formed XML", ok)
    except FileNotFoundError:
        import xml.dom.minidom
        try:
            xml.dom.minidom.parseString(seen.split("?>", 1)[1].split(">", 1)[1])
            check("1h conf is well-formed XML", True)
        except Exception as e:
            check("1h conf is well-formed XML", False, str(e))

# 2. Pinned files.
pins = [l.split() for l in open(os.path.join(FONTS, "SHA256SUMS")) if l.strip()]
check("2a four faces pinned", sorted(n for _, n in pins) == sorted(
    "LiberationSans-%s.ttf" % s for s in ("Regular", "Bold", "Italic", "BoldItalic")))
for h, n in pins:
    got = hashlib.sha256(open(os.path.join(FONTS, n), "rb").read()).hexdigest()
    check("2b %s matches its pin" % n, got == h)
check("2c licence shipped", os.path.getsize(os.path.join(FONTS, "LICENSE-LiberationSans.txt")) > 1000)

# 3. The shipped face draws the probe exactly as CI did.
g = defs("CI_FONT_WIDTH", "PROBE", "font_verdict")
w = probe_width(os.path.join(FONTS, "LiberationSans-Regular.ttf"), g["PROBE"], 17)
check("3a shipped Regular probe width %.1f == CI_FONT_WIDTH %.1f" % (w, g["CI_FONT_WIDTH"]),
      abs(w - g["CI_FONT_WIDTH"]) <= 0.5)

# 4. Verdict.
v = g["font_verdict"]
check("4a match: no FAIL, locally or in CI", not v(435.7, True)[1] and not v(435.9, False)[1])
check("4b local mismatch (Noto 458.8): FAIL", v(458.8, True)[1] and "458.8" in v(458.8, True)[0])
check("4c CI mismatch: WARN only, never FAIL",
      not v(495.9, False)[1] and "WARN" in v(495.9, False)[0])
check("4d report_font runs before the first check",
      SHOTS.index("\nwith sync_playwright() as p:") < SHOTS.index("    report_font(browser)")
      < SHOTS.index('for mode in ("light", "dark")', SHOTS.index("\nwith sync_playwright()")))

print("failed %d" % fails)
sys.exit(1 if fails else 0)
