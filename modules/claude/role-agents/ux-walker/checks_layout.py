#!/usr/bin/python3 -I
"""checks_layout.py: layout rules for the UX walker (#1055, phase 2).

Phase 2 of wiki/plans/ux-walker.md. Pure functions over the page facts
dict (facts.py, phase 1: boxes, overflow, view_w, doc_w) plus two facts
this module collects itself with add_layout_facts(page, facts):
  first_card_top  y of the first list card, or null (not the list page)
  clipped         elements whose own text is cut off by overflow:hidden
                  (not text-overflow:ellipsis, which is on purpose), and
                  words split over two lines where the CSS allows a
                  break anywhere (break-all, overflow-wrap:anywhere)
A fact that is missing is skipped, never a violation.

Each rule names the principle it enforces (ux-principles.md) and gives a
violation {key, rule, principle, element, msg}; key is the stable
"ux:PAGE:RULE:ELEMENT" of the plan. findings() turns violations into the
input of file-ux-cards.py (kind "rule").

  tap44    every tap target is at least 44x44 (Phone first)
  gap48    a destructive or back control is at least 48 px high and wide,
           and at least 8 px from any other tap target (#724 header gap)
  firstcard  first card top <= 300 px (#956)
  overflow   nothing wider than the screen (Phone first)
  clipped    no word cut off or split (#680)
"""
import json
import re
import sys

TAP_PX = 44
BIG_PX = 48
GAP_PX = 8
FIRST_CARD_MAX = 300

# Controls that must not sit next to another tap target (by label or selector).
RISKY = re.compile(r"(?i)\b(delete|remove|deny|discard|clear|stop|back|close)\b"
                   r"|^[x\u00d7]$|#(back|del)\w*")

LAYOUT_JS = r"""() => {
  const q = s => document.querySelector(s);
  const L = q('#list li:not(.grp)'), N = q('#nowl li');
  const F = N && N.offsetParent ? N : L;
  const out = {first_card_top: F ? Math.round(F.getBoundingClientRect().top) : null,
               clipped: []};
  const sel = e => e.id ? '#' + e.id : e.tagName.toLowerCase()
    + ([...e.classList].length ? '.' + [...e.classList].slice(0, 2).join('.') : '');
  for (const e of document.body.querySelectorAll('*')) {
    if (out.clipped.length >= 30) break;
    const s = getComputedStyle(e), r = e.getBoundingClientRect();
    if (!r.width || !r.height || s.visibility === 'hidden') continue;
    const own = [...e.childNodes].filter(n => n.nodeType === 3 && n.textContent.trim());
    if (!own.length) continue;
    const text = (e.innerText ?? e.textContent ?? '').trim().replace(/\s+/g, ' ').slice(0, 40);
    if ((s.overflowX === 'hidden' || s.overflow === 'hidden')
        && s.textOverflow !== 'ellipsis' && e.scrollWidth > e.clientWidth + 1) {
      out.clipped.push({sel: sel(e), text, why: 'cut'});
      continue;
    }
    if (s.wordBreak === 'break-all' || s.overflowWrap === 'anywhere') {
      for (const n of own) {
        for (const m of n.textContent.matchAll(/\S+/g)) {
          const g = document.createRange();
          g.setStart(n, m.index); g.setEnd(n, m.index + m[0].length);
          if (m[0].length > 1 && g.getClientRects().length > 1) {
            out.clipped.push({sel: sel(e), text: m[0].slice(0, 40), why: 'split'});
            break;
          }
        }
      }
    }
  }
  return out;
}"""


def add_layout_facts(page, facts):
    """Add first_card_top and clipped to the facts dict (browser page)."""
    facts.update(page.evaluate(LAYOUT_JS))
    return facts


def _v(rule, principle, el, msg):
    return {"rule": rule, "principle": principle, "element": el, "msg": msg}


def tap44(facts):
    return [_v("tap44", "Phone first", b["sel"],
               "tap target %dx%d px, under %d (%r)" % (b["w"], b["h"], TAP_PX, b["text"]))
            for b in facts.get("boxes", []) if b["w"] < TAP_PX or b["h"] < TAP_PX]


def _gap(a, b):
    """Distance in px between two boxes (0 when they touch or overlap)."""
    dx = max(a["x"] - (b["x"] + b["w"]), b["x"] - (a["x"] + a["w"]), 0)
    dy = max(a["y"] - (b["y"] + b["h"]), b["y"] - (a["y"] + a["h"]), 0)
    return (dx * dx + dy * dy) ** 0.5


def _inside(a, b):
    """Box a lies fully inside box b (a nested control, not a neighbour)."""
    return (a["x"] >= b["x"] and a["y"] >= b["y"]
            and a["x"] + a["w"] <= b["x"] + b["w"]
            and a["y"] + a["h"] <= b["y"] + b["h"])


def gap48(facts):
    boxes = facts.get("boxes", [])
    out = []
    for d in boxes:
        if not (RISKY.search(d["text"]) or RISKY.search(d["sel"].split(" > ")[-1])):
            continue
        if d["w"] < BIG_PX or d["h"] < BIG_PX:
            out.append(_v("gap48", "Header buttons keep their distance (#724)", d["sel"],
                          "%r is %dx%d px, under %d" % (d["text"], d["w"], d["h"], BIG_PX)))
        for n in boxes:
            if n is d or _inside(n, d) or _inside(d, n):
                continue
            g = _gap(d, n)
            if g < GAP_PX:
                out.append(_v("gap48", "Header buttons keep their distance (#724)", d["sel"],
                              "%r is %d px from %s, under %d" % (d["text"], g, n["sel"], GAP_PX)))
    return out


def firstcard(facts):
    y = facts.get("first_card_top")
    if y is None or y <= FIRST_CARD_MAX:
        return []
    return [_v("firstcard", "Little chrome above the first card (#956)", "#list",
               "first card top %d px, over %d" % (y, FIRST_CARD_MAX))]


def overflow(facts):
    out = [_v("overflow", "Phone first", b["sel"],
              "box crosses the screen edge (x %d, w %d, view %s)"
              % (b["x"], b["w"], facts.get("view_w")))
           for b in facts.get("overflow", [])]
    if not out and facts.get("doc_w", 0) > facts.get("view_w", 10 ** 9):
        out.append(_v("overflow", "Phone first", "html",
                      "page is %d px wide on a %d px view" % (facts["doc_w"], facts["view_w"])))
    return out


def clipped(facts):
    return [_v("clipped", "Chips never break inside a word (#680)", c["sel"],
               "text %s: %r" % ("cut off" if c.get("why") == "cut" else "split over lines",
                                c["text"]))
            for c in facts.get("clipped", [])]


RULES = (tap44, gap48, firstcard, overflow, clipped)


def check(facts, rules=None):
    """All violations of one page's facts, each once, rule order.
    rules: another rule list (checks_look.py reuses this)."""
    seen, out = set(), []
    for rule in rules or RULES:
        for v in rule(facts):
            k = (v["rule"], v["element"])
            if k not in seen:
                seen.add(k)
                out.append(v)
    return out


def _slug(s):
    return re.sub(r"[^A-Za-z0-9#._-]+", "-", s).strip("-")[:60] or "x"


def findings(page, facts, check_fn=None):
    """Violations as file-ux-cards.py input (kind rule, no fix file).
    check_fn: another rule set's check() (checks_look.py reuses this)."""
    return [{"key": "ux:%s:%s:%s" % (_slug(page), v["rule"], _slug(v["element"])),
             "title": ("%s: %s" % (v["rule"], v["msg"]))[:100],
             "body": "Page %s, %s. Principle: %s." % (page, v["msg"], v["principle"]),
             "kind": "rule"} for v in (check_fn or check)(facts)]


def main(argv):
    """checks_layout.py FACTS.json [...]: print findings JSON; exit 1 if any."""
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
