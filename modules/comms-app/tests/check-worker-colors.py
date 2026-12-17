#!/usr/bin/env python3
"""Check the worker colors in the app CSS pass contrast (#265, #952).

Usage: check-worker-colors.py        (reads the CSS from ../serve-comms-app.py, where it lives)
       check-worker-colors.py -      (reads the CSS from stdin, for mutant tests)

Each worker color (--w-gold, --w-blue, --w-green, --w-purple, --w-black) is a card
and status-block background, in light (body{}) and dark (body.dark{}).
Checks, per color and mode (WCAG 2.2 contrast ratio):
  --fg and --muted text on the background   >= 4.5 (SC 1.4.3)
  the shadow (--w-COLOR-sh) on the page --bg >= 3   (SC 1.4.11)
and that each worker name maps to its color:
  claude2 gold, claude3 blue, claude4 green, claude (manager) purple,
  claude5 black (#647: a chosen color, not a missing style).
Exit 0 ok, 1 findings (one line each).
Formula: https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html
"""
import importlib.util
import os
import re
import sys


def app_css():
    """The CSS string of serve-comms-app.py (imported, not copied)."""
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                     "serve-comms-app.py")
    spec = importlib.util.spec_from_file_location("serve_comms_app", p)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m.CSS


COLORS = ("gold", "blue", "green", "purple", "black",
          "teal", "magenta", "lime")
WORKERS = {"claude2": "gold", "claude3": "blue", "claude4": "green",
           "claude": "purple", "claude5": "black",
           "claude6": "teal", "claude7": "magenta", "claude8": "lime",
           "claude9": "teal"}  # #940: claude6.. get the next color


def lum(h):
    """Relative luminance of #rrggbb (WCAG 2.2 definition)."""
    c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    c = [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
         for x in c]
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


def ratio(a, b):
    hi, lo = sorted((lum(a), lum(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def hue(h):
    """Hue in degrees (0-360) of #rrggbb, or None for a gray."""
    r, g, b = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    hi, lo = max(r, g, b), min(r, g, b)
    if hi - lo < 0.05:
        return None
    d = hi - lo
    x = ((g - b) / d) % 6 if hi == r else (b - r) / d + 2 if hi == g else (r - g) / d + 4
    return x * 60


def hue_gap(a, b):
    g = abs(a - b) % 360
    return min(g, 360 - g)


def tokens(css, sel):
    """--name: #rrggbb (#rgb expanded) pairs from every rule whose selector is sel."""
    out = {}
    for body in re.findall(r"(?:^|[}\s])" + re.escape(sel) + r"\{([^}]*)\}", css):
        for k, h in re.findall(r"(--[-\w]+):#([0-9a-fA-F]{6}|[0-9a-fA-F]{3})\b", body):
            out[k] = "#" + (h if len(h) == 6 else "".join(x * 2 for x in h))
    return out


def main():
    css = sys.stdin.read() if sys.argv[1:] == ["-"] else app_css()
    light = tokens(css, "body")
    dark = dict(light, **tokens(css, "body.dark"))
    bad = []
    for mode, t in (("light", light), ("dark", dark)):
        for c in COLORS:
            bg, sh = t.get("--w-" + c), t.get("--w-%s-sh" % c)
            if not bg or not sh:
                bad.append("%s: --w-%s or its -sh missing" % (mode, c))
                continue
            for txt in ("--fg", "--muted"):
                r = ratio(t[txt], bg)
                if r < 4.5:
                    bad.append("%s %s: %s on %s is %.2f < 4.5"
                               % (mode, c, txt, bg, r))
            r = ratio(sh, t["--bg"])
            if r < 3:
                bad.append("%s %s: shadow %s on page is %.2f < 3"
                           % (mode, c, sh, r))
    # #969: red means danger only. Every worker/manager color (card
    # background and edge, both themes) keeps 40 degrees of hue from
    # the Stop all red (--stop) and the danger reds.
    for mode, t in (("light", light), ("dark", dark)):
        reds = [t[k] for k in ("--stop", "--danger", "--danger-fg") if k in t]
        for c in COLORS:
            for tok in ("--w-" + c, "--w-%s-sh" % c):
                hx = t.get(tok)
                hh = hue(hx) if hx else None
                for r in reds:
                    if hh is not None and hue_gap(hh, hue(r)) < 40:
                        bad.append("%s %s: %s %s is within 40 degrees of hue of danger red %s"
                                   % (mode, c, tok, hx, r))
    for w, c in WORKERS.items():
        want = "[data-w=%s]{--wbg:var(--w-%s);--wsh:var(--w-%s-sh)}" % (w, c, c)
        if want not in css:
            bad.append("map missing: " + want)
    for mode, t in (("light", light), ("dark", dark)):
        seen = {}
        for c in COLORS:  # #940: no two worker colors look alike
            k = (t.get("--w-" + c), t.get("--w-%s-sh" % c))
            if k in seen:
                bad.append("%s: %s and %s share a color" % (mode, c, seen[k]))
            seen[k] = c
    for n in range(10, 61):  # #940: later workers are styled too
        if "[data-w=claude%d]{--wbg:var(--w-" % n not in css:
            bad.append("map missing for claude%d" % n)
    for b in bad:
        print(b)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
