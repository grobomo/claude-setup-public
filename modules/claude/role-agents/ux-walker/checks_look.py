#!/usr/bin/python3 -I
"""checks_look.py: look rules for the UX walker (#1056, phase 3).

Phase 3 of wiki/plans/ux-walker.md. Pure functions over the page facts
dict, like checks_layout.py (phase 2). Facts read here:
  contrast   facts.py (phase 1): {sel, text, fg, bg, ratio} per text element
  console    facts.py (phase 1): console errors and uncaught page errors
  texts      add_look_facts(): {sel, text} own visible text per element
  animating  add_look_facts(): {sel, name} still animating under
             reduced motion (lib/look.py, shared with take-screenshots.py)
  taps       measure_tap(): {sel, ms} time from a tap to the first DOM
             change while the app's /api/ requests are held; ms null =
             no change within the wait
A fact that is missing is skipped, never a violation.

  contrast   text ratio >= 4.5:1 (WCAG 2.2 SC 1.4.3; #236). facts.py
             has no font size, so large text (3:1 allowed) is held to
             4.5 too: stricter, never misses a real failure.
  rawtoken   no variable or setting names (ROUTE_ENABLED) and no
             template leftovers (${x}, {{x}}) in visible text (#955)
  undefined  no "undefined", "NaN" or "[object Object]" in visible text
  motion     nothing animates under reduced motion (#133)
  tap100     every measured tap changes the page within 100 ms (#145)
  console    no console error or uncaught page error

Violations and findings have the same shape as checks_layout.py.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
# The reduced-motion steps are shared with CI (take-screenshots.py).
sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "comms-app", "tests", "lib"))
import checks_layout  # noqa: E402
from look import ANIMATING_JS, under_reduced_motion  # noqa: E402

MIN_RATIO = 4.5
TAP_MS = 100
TAP_WAIT_MS = 1000

# Words like ROUTE_ENABLED or CHECK_MIN_MB (caps with an underscore),
# and template syntax that was never filled in.
RAW = re.compile(r"\b[A-Z][A-Z0-9]*_[A-Z0-9_]*[A-Z0-9]\b|\$\{|\{\{|\}\}")
UNDEF = re.compile(r"\bundefined\b|\bNaN\b|\[object \w+\]")

TEXTS_JS = r"""() => {
  const sel = e => e.id ? '#' + e.id : e.tagName.toLowerCase()
    + ([...e.classList].length ? '.' + [...e.classList].slice(0, 2).join('.') : '');
  const out = [];
  for (const e of document.body.querySelectorAll('*')) {
    if (out.length >= 300) break;
    const r = e.getBoundingClientRect(), s = getComputedStyle(e);
    if (!r.width || !r.height || s.visibility === 'hidden') continue;
    const t = [...e.childNodes].filter(n => n.nodeType === 3)
      .map(n => n.textContent).join(' ').replace(/\s+/g, ' ').trim();
    if (t) out.push({sel: sel(e), text: t.slice(0, 200)});
  }
  return out;
}"""

# Before the tap: note the time of the first pointer/click event and
# of the first DOM change after it (any node, attribute or text).
TAP_ARM_JS = r"""() => {
  const w = window.__uxTap = {t0: null, t1: null};
  const go = () => { if (w.t0 === null) w.t0 = performance.now(); };
  for (const k of ['pointerdown', 'touchstart', 'mousedown', 'click'])
    document.addEventListener(k, go, {capture: true, once: true});
  w.mo = new MutationObserver(() => {
    if (w.t0 !== null && w.t1 === null) w.t1 = performance.now();
  });
  w.mo.observe(document.documentElement, {subtree: true, childList: true,
    attributes: true, characterData: true});
}"""
TAP_READ_JS = r"""() => {
  const w = window.__uxTap; w.mo.disconnect();
  return w.t0 === null || w.t1 === null ? null : Math.round(w.t1 - w.t0);
}"""


def add_look_facts(page, facts):
    """Add texts and animating to the facts dict (browser page)."""
    facts["texts"] = page.evaluate(TEXTS_JS)
    facts["animating"] = under_reduced_motion(page, ANIMATING_JS)
    return facts


def measure_tap(page, sel, facts, hold="**/api/**", wait_ms=TAP_WAIT_MS):
    """Tap sel with the app's requests held; append {sel, ms} to facts["taps"].

    Holding the requests is the point (plan decision 2): feedback must
    come from the page itself, before any server answer. The held
    requests are let go afterwards, also when the tap fails.
    """
    held = []
    page.route(hold, held.append)
    try:
        page.evaluate(TAP_ARM_JS)
        page.click(sel)
        page.wait_for_timeout(wait_ms)
        ms = page.evaluate(TAP_READ_JS)
    finally:
        page.unroute(hold)
        for r in held:
            try:
                r.continue_()
            except Exception:  # noqa: BLE001 - page moved on, route dead
                pass
    facts.setdefault("taps", []).append({"sel": sel, "ms": ms})
    return ms


_v = checks_layout._v


def contrast(facts):
    return [_v("contrast", "Button colors pass contrast (#236)", c["sel"],
               "text %r is %.2f:1, under %.1f (fg %s on bg %s)"
               % (c.get("text", "")[:30], c["ratio"], MIN_RATIO, c.get("fg"), c.get("bg")))
            for c in facts.get("contrast", [])
            if c.get("ratio") is not None and c["ratio"] < MIN_RATIO]


def _text_rule(rule, principle, pat, what):
    def f(facts):
        out = []
        for t in facts.get("texts", []):
            m = pat.search(t["text"])
            if m:
                out.append(_v(rule, principle, t["sel"],
                              "%s %r in %r" % (what, m.group(0), t["text"][:40])))
        return out
    f.__name__ = rule
    return f


rawtoken = _text_rule("rawtoken", "Plain words, no variable names (#955)", RAW,
                      "raw token")
undefined = _text_rule("undefined", "Plain words, no variable names (#955)", UNDEF,
                       "broken value")


def motion(facts):
    return [_v("motion", 'Respect "reduce motion" (#133)', a["sel"],
               "animation %r runs under reduced motion" % a.get("name"))
            for a in facts.get("animating", [])]


def tap100(facts):
    out = []
    for t in facts.get("taps", []):
        if t.get("ms") is None:
            out.append(_v("tap100", "Every tap shows feedback within 100 ms (#145)",
                          t["sel"], "no change on screen within %d ms of the tap"
                          % TAP_WAIT_MS))
        elif t["ms"] > TAP_MS:
            out.append(_v("tap100", "Every tap shows feedback within 100 ms (#145)",
                          t["sel"], "first change %d ms after the tap, over %d"
                          % (t["ms"], TAP_MS)))
    return out


def console(facts):
    # Element = the message without numbers (line, column, ids), so the
    # key stays the same from run to run.
    return [_v("console", "No page errors (take-screenshots.py fails on any)", re.sub(r"\d+", "", m)[:40], m[:160])
            for m in facts.get("console", [])]


RULES = (contrast, rawtoken, undefined, motion, tap100, console)


def check(facts):
    """All look violations of one page's facts, each once, rule order."""
    return checks_layout.check(facts, RULES)


def findings(page, facts):
    """Violations as file-ux-cards.py input (same shape as checks_layout)."""
    return checks_layout.findings(page, facts, check)


def main(argv):
    """checks_look.py FACTS.json [...]: print findings JSON; exit 1 if any."""
    if len(argv) < 2:
        print(__doc__.splitlines()[0])
        return 2
    allf = []
    for p in argv[1:]:
        name = p.rsplit("/", 1)[-1].removesuffix(".json")
        with open(p) as fh:
            allf += findings(name, json.load(fh))
    print(json.dumps({"findings": allf}, indent=1))
    return 1 if allf else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
