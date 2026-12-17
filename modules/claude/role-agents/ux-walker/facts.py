#!/usr/bin/python3 -I
"""facts.py BASE_URL OUT_DIR [PATH ...]: page facts for the UX walker (#1044).

Phase 1 of wiki/plans/ux-walker.md. Opens each PATH (default "/")
of BASE_URL at 390x844 (a phone) and writes OUT_DIR/NAME.json (the
facts) and OUT_DIR/NAME.png. NAME is the path without slashes
("list" for "/"). Facts are raw measurements, not verdicts; the
checks of phases 2-3 read them:
  boxes     every visible tap target (button, link, select, input,
            summary, role=button): sel, text, x, y, w, h
  overflow  doc_w vs view_w, and elements whose box crosses the
            right or left edge (not inside a scroll box)
  contrast  each visible element with its own text: fg, bg (first
            opaque ancestor background, white if none), ratio
            (WCAG 2 formula; alpha and background images ignored)
  console   console "error" messages and uncaught page errors
small_targets(facts, px) is the one rule phase 1 needs for its test
(a tap target under 44 px); phase 2 moves it to checks_layout.py.

Run it on the sample-data copy in the offline browser container:
  tools/check-comms-app-browser --run \\
    modules/claude/role-agents/ux-walker/facts.py DIR
(take-screenshots.sh starts the app, PW_CDP_URL is the container's
Chromium). Without PW_CDP_URL it launches the installed Chrome.
Exit 0 ok, 2 error (one line saying why).
"""
import json
import os
import sys

VIEW = {"width": 390, "height": 844}
TAP_PX = 44  # ux-principles.md: tap size

FACTS_JS = r"""() => {
  const vw = innerWidth, vh = innerHeight;
  const vis = e => {
    const r = e.getBoundingClientRect(), s = getComputedStyle(e);
    return r.width > 0 && r.height > 0 && s.visibility !== 'hidden'
      && s.display !== 'none';
  };
  const sel = e => {
    if (e.id) return '#' + e.id;
    let s = e.tagName.toLowerCase();
    const c = [...e.classList].slice(0, 2).join('.');
    if (c) s += '.' + c;
    const p = e.parentElement;
    if (p) {
      const same = [...p.children].filter(x => x.tagName === e.tagName);
      if (same.length > 1) s += ':nth-of-type(' + (same.indexOf(e) + 1) + ')';
      return sel(p) + ' > ' + s;
    }
    return s;
  };
  const txt = e => (e.innerText || e.value || e.getAttribute('aria-label')
    || '').trim().replace(/\s+/g, ' ').slice(0, 40);
  const box = e => {
    const r = e.getBoundingClientRect();
    return {sel: sel(e), text: txt(e), x: Math.round(r.left),
            y: Math.round(r.top), w: Math.round(r.width),
            h: Math.round(r.height)};
  };
  const TAP = 'button, a[href], select, input:not([type=hidden]), '
    + 'textarea, summary, [role=button]';
  const boxes = [...document.querySelectorAll(TAP)].filter(vis).map(box);
  const scrolls = e => {
    for (let p = e.parentElement; p && p !== document.body; p = p.parentElement) {
      const o = getComputedStyle(p).overflowX;
      if (o === 'auto' || o === 'scroll' || o === 'hidden') return true;
    }
    return false;
  };
  const out = [];
  for (const e of document.body.querySelectorAll('*')) {
    if (out.length >= 50 || !vis(e)) continue;
    const r = e.getBoundingClientRect();
    if ((r.right > vw + 1 || r.left < -1) && !scrolls(e)) out.push(box(e));
  }
  const rgba = c => {
    const m = c.match(/[\d.]+/g) || [0, 0, 0, 0];
    return m.map(Number).concat(m.length < 4 ? [1] : []).slice(0, 4);
  };
  const lum = ([r, g, b]) => {
    const f = v => (v /= 255) <= 0.03928 ? v / 12.92
      : Math.pow((v + 0.055) / 1.055, 2.4);
    return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b);
  };
  const bgOf = e => {
    for (let p = e; p; p = p.parentElement) {
      const c = rgba(getComputedStyle(p).backgroundColor);
      if (c[3] > 0.5) return c;
    }
    return [255, 255, 255, 1];
  };
  const contrast = [];
  for (const e of document.body.querySelectorAll('*')) {
    if (contrast.length >= 300 || !vis(e)) continue;
    const own = [...e.childNodes].some(n => n.nodeType === 3 && n.textContent.trim());
    if (!own) continue;
    const fg = rgba(getComputedStyle(e).color), bg = bgOf(e);
    const a = lum(fg), b = lum(bg);
    const ratio = (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
    contrast.push({sel: sel(e), text: txt(e), fg: fg.slice(0, 3),
                   bg: bg.slice(0, 3), ratio: Math.round(ratio * 100) / 100});
  }
  return {url: location.pathname + location.search, view_w: vw, view_h: vh,
          doc_w: document.documentElement.scrollWidth, boxes,
          overflow: out, contrast};
}"""


def watch_console(page):
    """Start collecting console errors; returns the list it fills."""
    msgs = []
    page.on("console", lambda m: m.type == "error"
            and msgs.append("console: " + m.text[:200]))
    page.on("pageerror", lambda e: msgs.append("pageerror: " + str(e)[:200]))
    return msgs


def collect(page, console=None):
    """The facts of the page as it is now (a dict, JSON-ready)."""
    f = page.evaluate(FACTS_JS)
    f["console"] = list(console or [])
    return f


def small_targets(facts, px=TAP_PX):
    """Tap targets narrower or lower than px (ux-principles.md)."""
    return [b for b in facts["boxes"] if b["w"] < px or b["h"] < px]


def page_name(path):
    return path.strip("/").replace("/", "-") or "list"


def main(argv):
    if len(argv) < 3:
        print(__doc__.splitlines()[0]); return 2
    base, out, paths = argv[1].rstrip("/"), argv[2], argv[3:] or ["/"]
    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        print("no playwright (see tools/check-comms-app-browser --run)")
        return 2
    try:
        with sync_playwright() as p:
            cdp = os.environ.get("PW_CDP_URL")
            b = (p.chromium.connect_over_cdp(cdp) if cdp
                 else p.chromium.launch(channel="chrome"))
            ctx = b.new_context(viewport=VIEW, locale="en-US")
            page = ctx.new_page()
            msgs = watch_console(page)
            for path in paths:
                del msgs[:]
                page.goto(base + path, timeout=15000)
                page.wait_for_load_state("networkidle", timeout=15000)
                n = page_name(path)
                f = collect(page, msgs)
                with open(os.path.join(out, n + ".json"), "w") as fh:
                    json.dump(f, fh, indent=1)
                page.screenshot(path=os.path.join(out, n + ".png"))
                print("facts %s: %d boxes, %d small, %d overflow, %d console"
                      % (n, len(f["boxes"]), len(small_targets(f)),
                         len(f["overflow"]), len(f["console"])))
            ctx.close()
            b.close()
    except Exception as e:  # noqa: BLE001 -- one line for the journal
        print("facts failed: %s" % str(e).splitlines()[0][:160])
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
