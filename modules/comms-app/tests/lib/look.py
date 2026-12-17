"""Look checks shared by CI and the UX walker (#1056, from #133).

take-screenshots.py (CI, fixed pages) and the UX walker
(modules/claude/role-agents/ux-walker/checks_look.py, walked pages)
both check "reduce motion": with prefers-reduced-motion emulated,
every animation is off (ux-principles.md "Respect reduce motion",
#133; test: animationName is "none"). The emulate / read / restore
steps live here once, so the two cannot drift apart.

No browser import: a stub page with emulate_media() and evaluate()
tests it (ux-walker/tests/test_checks_look.py).
"""

# Visible elements whose computed animation is not "none" (cap 30).
# Run it under reduced motion: every hit is an animation with no off switch.
ANIMATING_JS = r"""() => {
  const sel = e => e.id ? '#' + e.id : e.tagName.toLowerCase()
    + ([...e.classList].length ? '.' + [...e.classList].slice(0, 2).join('.') : '');
  const out = [];
  for (const e of document.querySelectorAll('*')) {
    if (out.length >= 30) break;
    const s = getComputedStyle(e);
    if (s.animationName === 'none' || s.display === 'none') continue;
    out.push({sel: sel(e), name: s.animationName});
  }
  return out;
}"""


def under_reduced_motion(page, js, arg=None):
    """page.evaluate(js[, arg]) with prefers-reduced-motion "reduce".

    The media is set back to "no-preference" afterwards, also when the
    evaluate raises, so a failed check never leaves later checks of
    the same page running without motion.
    """
    page.emulate_media(reduced_motion="reduce")
    try:
        return page.evaluate(js) if arg is None else page.evaluate(js, arg)
    finally:
        page.emulate_media(reduced_motion="no-preference")
