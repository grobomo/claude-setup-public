"""tap(): click a button; on failure say what sits on top (#867).

Used by newform_close_matrix() in take-screenshots.py. A covered or
moving button made page.click retry for 30 s and end the whole matrix
with an unreadable Playwright timeout. This keeps the full default
wait (a short one would add false FAILs under load) and only after
the click has really failed it looks at the page: which element is at
the button's centre, then a screenshot, then a RuntimeError that
names the case and that element. No browser import: a stub page
tests it (tests/test_tap_explain.py).
"""

WHO_IS_ON_TOP = """(s)=>{var b=document.querySelector(s);
  if(!b)return 'missing';var r=b.getBoundingClientRect(),
  e=document.elementFromPoint(r.left+r.width/2,r.top+r.height/2);
  return (e&&(e.id||e.tagName))+' over '+s+' '
    +[r.left,r.top,r.right,r.bottom].map(Math.round)}"""


def tap(page, sel, tag, snap, shot="24-newform-close-281"):
    """page.click(sel) with the default wait; on failure snap(page,
    shot) and raise RuntimeError naming tag, sel and the cover."""
    try:
        page.click(sel)
    except Exception as e:
        top = page.evaluate(WHO_IS_ON_TOP, sel)
        snap(page, shot)
        raise RuntimeError(
            f"#281 tap {sel} failed ({tag}): {top}; {str(e)[:120]}")
