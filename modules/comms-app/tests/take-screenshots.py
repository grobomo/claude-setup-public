#!/usr/bin/env python3
"""take-screenshots.py BASE_URL OUT_DIR: phone-size PNGs of comms-app.

Light and dark, phone size (PHONE_W x PHONE_H): list, new issue, thread, settings, search (text),
chat, schedule calendar rows (#513) and grid (#518) views. Uses the installed Chrome (channel="chrome"). Exit 1 on any
page JavaScript error (listed in OUT_DIR/errors.txt).
"""
import json, os, re, time, sys
from playwright.sync_api import sync_playwright, Page
# -I drops the script's folder from sys.path; add our lib/ explicitly
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(
    __file__)), "lib"))
from issue_route import route_issue, watch_issue_requests  # noqa: E402
import safe_route  # noqa: E402
from now_route import now_list_handler  # noqa: E402
from tap_explain import tap as tap_explain  # noqa: E402
from wait_held import wait_held  # noqa: E402
from look import under_reduced_motion  # noqa: E402
from tap44 import small_buttons, HEADER_BUTTONS  # noqa: E402
safe_route.install(Page)  # #378: every page.route survives a late fulfill

# #958: the one phone size; every check uses these
PHONE_W, PHONE_H = 375, 844
base, out = sys.argv[1], sys.argv[2]
# #951: a busy server needs longer waits; tools/check-comms-app-browser sets this.
SHOT_TIMEOUT_MS = int(os.environ.get("SHOT_TIMEOUT_MS") or 30000)
errors = []
fails = []  # every failed check, so one CI run shows all

def busy_now():
    """loadavg and MemAvailable, to tell a slow server from a bug (#951)."""
    try:
        la = open("/proc/loadavg").read().split()[0]
        mem = [l for l in open("/proc/meminfo") if l.startswith("MemAvailable:")]
        return "loadavg %s, MemAvailable %d MB" % (la, int(mem[0].split()[1]) // 1024)
    except (OSError, IndexError, ValueError):
        return "loadavg/MemAvailable unreadable"

def fail(msg):
    print("FAIL", msg, flush=True); fails.append(str(msg))
    if "Timeout" in str(msg):  # #951: the selector is in the message
        print("  timeout after %d ms; %s" % (SHOT_TIMEOUT_MS, busy_now()), flush=True)

def noise_png(w=1600, name="noise.png"):
    """w x w random RGB PNG (1600: ~7.7 MB): too big as PNG at any
    size the app tries first, so it must fall back to JPEG."""
    import struct, zlib
    def ch(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    raw = b"".join(b"\0" + os.urandom(w * 3) for _ in range(w))
    return {"name": name, "mimeType": "image/png",
            "buffer": b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, w, 8, 2, 0, 0, 0))
            + ch(b"IDAT", zlib.compress(raw, 1)) + ch(b"IEND", b"")}

def solid_png(w, rgb, name):
    """w x w PNG of one color (#349: a pixel check needs a known color)."""
    import struct, zlib
    def ch(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    raw = (b"\0" + bytes(rgb) * w) * w
    return {"name": name, "mimeType": "image/png",
            "buffer": b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, w, 8, 2, 0, 0, 0))
            + ch(b"IDAT", zlib.compress(raw)) + ch(b"IEND", b"")}

def sketch_picture():
    """#349: a picture on the sketch pad sits under the ink: the pen
    covers it, the eraser removes ink but never the picture, undo
    removes it; a photo too big as PNG is sent as JPEG under 1 MB.
    Own context at 3x pixels like a phone (at 1x the photo fits as
    PNG, so the JPEG path never ran); /api/sketch is caught, so no
    item lands in the test secretary queue (SECRETARY)."""
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                              device_scale_factor=3, locale="en-US")
    page = ctx.new_page()
    sent = []
    page.route("**/api/sketch", lambda r: (sent.append(r.request.post_data),
               r.fulfill(json={"ok": True, "msg": "sent"})))
    page.goto(base + "/sketch")
    def mid():  # RGB at the canvas center
        return page.evaluate("(()=>{var c=document.getElementById('pad');return [...c.getContext('2d')"
                             ".getImageData(c.width>>1,c.height>>1,1,1).data].slice(0,3)})()")
    def stroke():
        b = page.locator("#pad").bounding_box()
        y = b["y"] + b["height"] / 2
        page.mouse.move(b["x"] + b["width"] * .3, y); page.mouse.down()
        page.mouse.move(b["x"] + b["width"] * .7, y, steps=8); page.mouse.up()
    page.set_input_files("#kpicf", solid_png(50, (200, 0, 0), "red.png"))
    page.wait_for_selector("#msg >> text=picture added", timeout=10000)
    steps = [("picture", mid())]
    page.click("#pen3"); stroke(); steps.append(("pen", mid()))
    page.click("#erase"); stroke(); steps.append(("eraser", mid()))
    for _ in range(3):
        page.click("#undo")
    steps.append(("undo", mid()))
    want = [[200, 0, 0], [17, 17, 17], [200, 0, 0], [255, 255, 255]]
    if [x[1] for x in steps] != want:
        fail("#349 sketch picture layers: %r" % steps)
    page.click("#erase")
    page.set_input_files("#kpicf", noise_png())
    page.wait_for_selector("#msg >> text=picture added", timeout=60000)
    page.click("#ksend")
    for _ in range(100):
        if sent:
            break
        page.wait_for_timeout(100)
    d = json.loads(sent[0]).get("png", "") if sent else ""
    if not d.startswith("data:image/jpeg") or len(d) * .75 > 950000:
        fail("#349 big sketch not JPEG under 1 MB: %r %d" % (d[:20], len(d)))
    ctx.close()

def shots(page, mode):
    def snap(name):
        page.wait_for_timeout(400)  # let CSS transitions finish
        page.screenshot(path=os.path.join(out, f"{mode}-{name}.png"))
    def tap44(where):
        # #4285: shown header buttons measure at least 44x44 (#4274)
        bx = {}
        for sel in HEADER_BUTTONS:
            el = page.locator("h1 " + sel)
            bx[sel] = el.bounding_box() if el.count() and el.is_visible() else None
        for b in small_buttons(bx):
            fail(f"#4274 {where}: header button under 44x44: {b}")
    def hq_align(where):
        # #215: "?" level with the title icons, not on the chat button.
        hb = page.locator("#help").bounding_box()
        c = page.locator("#chattab")
        vis = c.count() and c.is_visible()
        cb = c.bounding_box() if vis else page.locator("h1").bounding_box()
        if abs((hb["y"] + hb["height"] / 2)
               - (cb["y"] + cb["height"] / 2)) > 3:
            fail(f"#215 ? not level on {where}: {hb} {cb}")
        if vis and hb["x"] - (cb["x"] + cb["width"]) < 6:
            fail(f"#215 ? overlaps chat on {where}: {hb} {cb}")
    def no_help_over(where):
        # #972: a form dialog owns the screen: "?" is hidden or does
        # not touch the dialog box (the x sits in its top-right).
        h = page.locator("#help")
        if not h.is_visible():
            return
        hb, bb = h.bounding_box(), page.locator(
            "#newbox:visible, #setbox:visible").first.bounding_box()
        if (hb["x"] < bb["x"] + bb["width"] and hb["x"] + hb["width"] > bb["x"]
                and hb["y"] < bb["y"] + bb["height"]
                and hb["y"] + hb["height"] > bb["y"]):
            fail(f"#972 ? over the {where} dialog: {hb} {bb}")
    def chat_by_help(where):
        # #217: the last title icon (chat; + on the chat page) sits
        # just left of "?" on every page: not mid-row (sub-pages
        # floated it), not under "?" (gap at least 0, at most 32).
        gap = page.evaluate("""(()=>{let h=document.getElementById(
          'help').getBoundingClientRect(),v=[...document.querySelectorAll(
          '#hicons>*')].filter(e=>e.offsetParent);if(!v.length)return null;
          let b=v[v.length-1].getBoundingClientRect();
          return h.left-b.right})()""")
        if gap is not None and not 0 <= gap <= 32:
            fail(f"#217 title icon not beside ? on {where}: gap {gap:.0f}")
    page.goto(base + "/")
    page.wait_for_selector("#list li")
    snap("1-list"); tap44("list")
    hq_align("list"); chat_by_help("list")
    # #215: chat button in the title row by default, lined up with
    # the other title icons, icon left of its text, row not cut off.
    if not page.is_visible("h1 #hicons #chattab"):
        fail("#215 chat button not in the title row by default")
    else:
        cb, rb = page.locator("#chattab").bounding_box(), page.locator("#refresh").bounding_box()
        if abs((cb["y"] + cb["height"] / 2) - (rb["y"] + rb["height"] / 2)) > 1 or abs(cb["height"] - rb["height"]) > 1:
            fail(f"#215 chat button not aligned with refresh: {cb} {rb}")
        sb, tb = page.locator("#chattab svg").bounding_box(), page.locator("#chattab span:not(#chatbadge)").bounding_box()
        if not sb["x"] + sb["width"] <= tb["x"]:
            fail("#215 chat icon not left of the text")
        if page.evaluate("(h=>h.scrollWidth>h.clientWidth)(document.querySelector('h1'))"):
            fail("#215 title row overflows at %d px" % PHONE_W)
    # #68: a button per Actions run waiting for approval (fake o/d)
    page.wait_for_selector("#approve button")
    if page.inner_text("#approve button") != "Approve: deploy-fleet":
        fail("approve button: %r" % page.inner_text("#approve"))
    # #133: refresh -> cards drop in, bottom first, all within 1 s;
    # none with "reduce motion".
    # #867: tap and read in ONE tick (state, not time). Read 150 ms
    # later, a busy server's list reply could land first and run
    # drop(t) again, which skips rows already done (g > 400 ms):
    # a false "refresh drop" FAIL that CI never saw.
    r, sd = page.evaluate("(()=>{document.getElementById('refresh')"
                          ".click();let L=[...document.getElementById("
                          "'list').children].filter(e=>!e.hidden);"
                          "return [[L.length,L.filter(e=>e.classList"
                          ".contains('drop')).length,L.map(e=>{let v="
                          "parseInt(e.style.animationDelay);return "
                          "isNaN(v)?null:v}),getComputedStyle(L[0])"
                          ".animationName],['usage','cstat'].map(i=>{"
                          "var e=document.getElementById(i);if(!e"
                          ".offsetHeight)return null;return e.classList"
                          ".contains('drop')?parseInt(e.style"
                          ".animationDelay):-1})]})()")
    page.wait_for_timeout(150)  # picture only, mid-fall
    page.screenshot(path=os.path.join(out, f"{mode}-1b-refresh-drop.png"))
    n, nd, dl, an = r
    # v2: only on-screen rows fall, as a top prefix (v5: no cap)
    # (hidden list copies of Now/pinned rows skipped, #186);
    # the rest have no drop and no delay (NaN -> None).
    dd = [d for d in dl if d is not None]
    # v7: delays may shift back (<= 0) if fresh data redrew mid-fall
    if not (n > 1 and 1 <= nd and nd == len(dd) and -400 < dd[-1] <= 0
            and dl[:nd] == dd and dd == sorted(dd, reverse=True)
            and (nd < 2 or dd[-2] - dd[-1] == 60) and an == "drop"):
        fail("refresh drop: %r" % r)
    an = under_reduced_motion(  # lib/look.py, shared with the walker
        page, "(()=>{document.getElementById('refresh')"
        ".click();return getComputedStyle(document"
        ".querySelector('#list>.drop')).animationName})()")
    if an != "none":
        fail("reduce motion still animates: %r" % an)
    # #133: the status lines fall too, after the top card. An empty
    # one (no height, e.g. no Claude status in CI) is skipped (v2).
    # sd: read in the tap's tick above (#867).
    sd = [x for x in sd if x is not None]
    if not sd or not min(sd) > dl[0]:
        fail("status lines: %r vs %r" % (sd, dl[0]))
    # #133 v7: the drop starts in the tap's own tick, before the list
    # fetch answers (held 0.8 s here): bottom row delay 0. The search
    # bar falls after every row, with its own heavier bounce.
    page.wait_for_timeout(1500)
    r = page.evaluate(r"""(()=>{let f=window.fetch;window.fetch=u=>
      /api\/list/.test(u)?new Promise(o=>setTimeout(()=>o(f(u)),800))
      :f(u);document.getElementById('refresh').click();window.fetch=f;
      let G=e=>parseInt(e.style.animationDelay),D=[...document
      .querySelectorAll('.drop')].map(G),s=document.getElementById(
      'sbar');return [D.length,Math.min(...D),Math.max(...[...document
      .querySelectorAll('li.drop')].map(G)),s.classList
      .contains('drop')?parseInt(s.style.animationDelay):null,
      getComputedStyle(s).animationName]})()""")
    if not (r[0] >= 3 and -2 <= r[1] <= 0 and r[3] > r[2]
            and r[4] == "dropbig"):
        fail("#133 v7 drop at once / search bar: %r" % (r,))
    an = under_reduced_motion(page, "getComputedStyle(document"
                              ".getElementById('sbar')).animationName")
    if an != "none":
        fail("reduce motion: search bar still animates: %r" % an)
    page.wait_for_timeout(500)  # held fetch answers before v6
    # #133 v6: cards below the screen fall too, until 10 cards fall.
    # All fake cards (< 10, in Now, pinned and list groups) must fall,
    # including at least one below the screen. Where each card sits is
    # read BEFORE the click: mid-fall the transform moves it up.
    page.wait_for_timeout(1500)  # earlier drops end, class removed
    page.set_viewport_size({"width": PHONE_W, "height": 250})
    page.evaluate("scrollTo(0,0)")
    if page.evaluate("document.querySelectorAll('.drop').length"):
        fail("drop class left over before v6 check")
    q = ("[...document.querySelectorAll('#nowl>li,#pins>li,#list>li')]"
         ".filter(e=>e.offsetHeight&&!e.classList.contains('grp'))")
    u = page.evaluate(q + ".map(e=>e.getBoundingClientRect().top"
                      ">=innerHeight)")
    page.click("#refresh")
    page.wait_for_selector("#list>.drop")
    d = page.evaluate(q + ".map(e=>e.classList.contains('drop'))")
    page.set_viewport_size({"width": PHONE_W, "height": PHONE_H})
    if len(u) < 3 or len(d) != len(u) or not all(d) or not any(u):
        fail("rows below screen: %r %r" % (u, d))
    # #133: pull-down refresh is a page reload: same drop.
    # v7: lines filled after the tap-time drop join when the list
    # fetch lands (re-drop), so check after that response.
    with page.expect_response(lambda r: "api/list" in r.url):
        page.reload()
    page.wait_for_timeout(100)
    if not page.evaluate("document.getElementById('usage')"
                         ".classList.contains('drop')"):
        fail("reload: status lines did not drop")
    # #1639: the panel opened or tapped last is in front.
    def front_is(sel):
        return page.evaluate(
            "s=>{var r=document.querySelector(s).getBoundingClientRect();"
            "var e=document.elementFromPoint(r.left+r.width/2,"
            "r.top+r.height/2);return !!(e&&e.closest(s))}", sel)
    page.evaluate("document.getElementById('chattab').click()")
    page.evaluate("document.getElementById('new').click()")
    if not front_is("#newmodal"):
        fail("#1639 new issue form is behind the chat panel")
    page.evaluate("document.getElementById('chatpanel')"
                  ".dispatchEvent(new Event('pointerdown'))")
    if not front_is("#chatpanel"):
        fail("#1639 tapping the chat did not bring it to front")
    page.evaluate("document.getElementById('newclose').click()")
    page.evaluate("document.getElementById('new').click()")
    if not front_is("#newmodal"):
        fail("#1639 pressing + again did not put the form in front")
    page.evaluate("document.getElementById('newclose').click()")
    # #1639: the issue detail (#modal) joins the band: open last or
    # tapped last, it is in front of the chat panel.
    page.evaluate("document.getElementById('modal').hidden=false")
    if not front_is("#modal"):
        fail("#1639 issue detail is behind the chat panel")
    page.evaluate("document.getElementById('chatpanel')"
                  ".dispatchEvent(new Event('pointerdown'))")
    if not front_is("#chatpanel"):
        fail("#1639 chat tap did not beat the issue detail")
    page.evaluate("document.getElementById('modal')"
                  ".dispatchEvent(new Event('pointerdown'))")
    if front_is("#chatpanel"):
        fail("#1639 tapping the issue did not bring it to front")
    page.evaluate("document.getElementById('modal').hidden=true")
    page.evaluate("document.getElementById('cpmin').click()")
    page.click("#new"); no_help_over("New issue"); snap("2-new-issue");     # #176: on a short phone screen (browser bars take ~240 px
    # of 844) Create shows without scrolling.
    page.set_viewport_size({"width": PHONE_W, "height": 600})
    page.wait_for_timeout(200)
    # worst case: the Project row shown (2+ projects). Set and read in
    # one evaluate: /api/labels may hide it at any moment (race).
    r = page.evaluate("(document.getElementById('nprojl').hidden=false,"
                      "[document.getElementById('ncreate')"
                      ".getBoundingClientRect().bottom,innerHeight])")
    page.set_viewport_size({"width": PHONE_W, "height": PHONE_H})
    # #203: a paste with no picture is never silent (iPhone case).
    page.evaluate("(()=>{var b=document.getElementById('nbody'),"
                  "e=new Event('paste');e.clipboardData={types:[]};"
                  "b.dispatchEvent(e)})()")
    page.wait_for_timeout(200)
    m = page.text_content("#nmsg")
    if "no picture in that paste" not in (m or ""):
        fail("silent paste: %r" % m)
    if r[0] > r[1]:
        fail("#176 Create below the fold: %r" % r)
    page.click("#newclose")
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments >> text=c5"); snap("3-thread"); tap44("card")
    # #4540: the worker holding the card shows its status block in the
    # details view (same builder as the main page); the live poll
    # (5 s) draws it, nothing above the thread before.
    if page.query_selector("#mwork .cb"):
        fail("#4540 status block shown for a free card")
    def iw(d):
        d["block"] = {"name": "claude2", "task": "#2 fixing",
                      "step": "Writing tests", "idle": "", "effort": "low"}
    iw = route_issue(page, base, 2, iw)  # #378: fetch once, then route
    try:
        page.wait_for_selector("#mwork .cb[data-w=claude2]", timeout=12000)
    except Exception:
        fail("#4540 details view shows no status block for the held card")
    if "Writing tests" not in page.inner_text("#mwork"):
        fail("#4540 status block has no step text")
    # #4660: the thread opens scrolled to the newest comment, so the
    # block (top of #scr) was off screen in this shot. Scroll it in
    # and check it is inside the phone viewport before the snap.
    page.eval_on_selector("#mwork", "e=>e.scrollIntoView({block:'start'})")
    wb = page.locator("#mwork .cb").bounding_box()
    sb = page.locator("#scr").bounding_box()
    if (not wb or not sb or wb["y"] < sb["y"]
            or wb["y"] + wb["height"] > sb["y"] + sb["height"]):
        fail("#4660 status block off screen in the shot: %r" % wb)
    snap("3-thread-worker-block")
    page.unroute("**/api/issue/2*", iw)
    page.wait_for_selector("#mwork:empty", state="attached", timeout=12000)
    # #973: status chip and priority select: one row, equal height, one line.
    sp = page.evaluate("(()=>{var a=document.getElementById('ms'),"
                       "b=document.getElementById('mp'),"
                       "r=a.getBoundingClientRect(),q=b.getBoundingClientRect();"
                       "return [r.height,q.height,a.scrollWidth>a.clientWidth+1,"
                       "a.textContent.length,Math.abs(r.top-q.top)]})()")
    if not sp[3] or abs(sp[0] - sp[1]) > 2 or sp[0] < 44 or sp[2] or sp[4] > 2:
        fail("#973 status/priority controls differ: %r" % sp)
    # #121: a reaction count must fit its button (no overlap).
    over = page.evaluate("[...document.querySelectorAll('.re button')]"
                         ".filter(b=>b.scrollWidth>b.clientWidth+1)"
                         ".map(b=>b.textContent)")
    if over:
        fail("reaction text overflows: %r" % over)
    # #176: links in comments (URL, owner/repo#N to GitHub, #N in-app).
    hrefs = page.evaluate("[...document.querySelectorAll('#comments a')].map(a=>a.getAttribute('href'))")
    want = ["#", "https://github.com/o/x/issues/7", "https://example.com/a"]
    if hrefs != want:
        fail("comment links: %r != %r" % (hrefs, want))
    # #220: tap a web link -> Open / Summarize / Copy; Summarize
    # shows the fake summarizer's text, labelled, under the link.
    page.click("#comments a[href='https://example.com/a']")
    b = page.locator("#comments .lmenu button").all_inner_texts()
    if b != ["Open", "Summarize", "Copy"]:
        fail("#220 link menu: %r" % b)
    snap("3-link-menu")
    page.click("#comments .lmenu button:has-text('Summarize')")
    page.wait_for_selector("#comments .lookup >> text=line one", timeout=10000)
    t = page.inner_text("#comments .lookup")
    if "unverified" not in t or "untrusted" in t:
        fail("#220 summary text: %r" % t)
    snap("3-link-summary")
    page.evaluate("document.querySelectorAll('#comments .lookup').forEach(e=>e.remove())")
    # #115: GitHub UTC times shown in the phone's zone (Chicago here).
    # tm() is private to the app, so read the rendered label:
    # fake comment 2026-01-01T07:00:00Z = 1:00 AM CST.
    shown_t = " | ".join(page.evaluate(
        "[...document.querySelectorAll('#comments small')]"
        ".map(s=>s.textContent)"))
    if "1:00" not in shown_t or "CST" not in shown_t:
        fail("comment time not local: %r" % shown_t)
    # #102: "..." menu; own comment gets Edit + Delete, Claude's not.
    page.click(".c:has-text('mine') .more"); snap("3b-menu")
    got = page.evaluate("[...document.querySelectorAll('.menu button')].map(b=>b.textContent)")
    if got != ["Copy", "Reply", "GitHub", "Edit", "Delete"]:
        fail("menu items: %r" % got)
    # #957 (walk finding 9): menu taps 44 px high, Delete at least
    # 8 px from Edit (same row: side gap; wrapped: row gap), and the
    # reaction row still one line (#217).
    mr = page.evaluate("""(() => {const R=e=>e.getBoundingClientRect(),
      B=[...document.querySelectorAll('.menu button')],
      e=R(B[3]),d=R(B[4]),
      x=[...B[0].closest('.c').querySelectorAll('.re button')].map(b=>R(b).top);
      return [Math.min(...B.map(b=>R(b).height)),
        Math.abs(e.top-d.top)<2?d.left-e.right:d.top-e.bottom,
        Math.max(...x)-Math.min(...x)]})()""")
    if mr[0] < 44 or mr[1] < 8 or mr[2] > 1:
        fail("#957 menu: min height %.1f (44), Edit-Delete gap %.1f"
             " (8), reaction row spread %.1f (one line)" % tuple(mr))
    # #169: Copy over plain http (no navigator.clipboard): the
    # fallback copies the comment text via execCommand("copy").
    page.evaluate("""Object.defineProperty(navigator,'clipboard',
      {value:undefined,configurable:true});window._cp=null;
      document.execCommand=function(c){window._cp=[c,
      document.activeElement.value];return true}""")
    page.click(".menu >> text=Copy")
    cp = page.evaluate("window._cp")
    left = page.evaluate("document.querySelectorAll('textarea[readonly]').length")
    if (not cp or cp[0] != "copy" or "mine" not in (cp[1] or "")
            or page.text_content("#msg") != "copied" or left):
        fail("copy fallback: %r msg=%r left=%r"
                         % (cp, page.text_content("#msg"), left))
    page.click(".c:has-text('[claude]') .more")
    got = page.evaluate("[...document.querySelectorAll('.menu button')].map(b=>b.textContent)")
    if "Edit" in got or "Delete" in got:
        fail("Claude's message editable: %r" % got)
    with page.expect_request("**/api/issue/4"):
        page.click("#comments a >> text=#4")
    # #168: back returns to the issue the link was tapped in (#2);
    # back again closes; holding back 1 s goes straight to the list.
    page.wait_for_selector("#title >> text=/^#4/")
    page.click("#close")
    page.wait_for_selector("#comments >> text=mine")
    if (page.is_hidden("#modal")
            or not page.text_content("#title").startswith("#2 needs you")):
        fail("#168 back: %r" % page.text_content("#title"))
    page.click("#close")
    if not page.is_hidden("#modal"):
        fail("#168 second back did not close")
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments >> text=mine")
    page.click("#comments a >> text=#4")
    page.wait_for_selector("#title >> text=/^#4/")
    page.hover("#close"); page.mouse.down(); page.wait_for_timeout(1200)
    page.mouse.up()
    if not page.is_hidden("#modal"):
        fail("#168 hold 1 s did not go to the list")
    # #1012: at 375 px the title is one line (one client rect for its
    # text) and the header buttons stay inside the screen.
    g = page.evaluate("""(()=>{var h=document.getElementById('home'),
      r=document.createRange();r.selectNodeContents(h.firstChild);
      var b=document.getElementById('hicons').getBoundingClientRect();
      return [r.getClientRects().length,
        Math.max.apply(null,[].map.call(document.querySelectorAll('#hicons button:not([hidden])'),
          e=>e.getBoundingClientRect().right)), innerWidth]})()""")
    if g[0] != 1 or g[1] > g[2]:
        fail("#1012 title not one line or buttons off screen: %r" % g)
    # #208: the "Claude todo" title shows dimmed above a sheet; a tap
    # on it goes to the list from an issue (stack cleared) and from
    # the new-issue form. Tap the strip between title top and sheet.
    def tap_title(box):
        y = page.evaluate("b=>{var r=document.getElementById('home')"
                          ".getBoundingClientRect(),t=document.getElementById(b)"
                          ".getBoundingClientRect().top;return [r.left+r.width/2,"
                          "Math.max(r.top,0),Math.min(r.bottom,t)]}", box)
        if y[2] - y[1] < 2:
            fail("#208 title not visible above #%s: %r" % (box, y))
        page.mouse.click(y[0], (y[1] + y[2]) / 2)
    page.evaluate("scrollTo(0,0)")
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments >> text=mine")
    page.click("#comments a >> text=#4")
    page.wait_for_selector("#title >> text=/^#4/")
    tap_title("box")
    if not page.is_hidden("#modal"):
        fail("#208 title tap did not close the issue")
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments >> text=mine")
    page.click("#close")
    if not page.is_hidden("#modal"):
        fail("#208 title tap left the back stack")
    page.click("#new"); page.wait_for_selector("#newmodal:not([hidden])")
    tap_title("newbox")
    if not page.is_hidden("#newmodal"):
        fail("#208 title tap did not close new issue")
    u = page.url
    with page.expect_request(lambda r: "api/list?fresh=1" in r.url):
        page.click("#home")  # nothing open: refresh (item 719)
    if page.evaluate("scrollY") != 0 or page.url != u:
        fail("#208 title tap on the list: %s" % page.url)
    page.goto(base + "/"); page.wait_for_selector("#list li")
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments >> text=c5")
    page.click("#close")
    page.click("#help"); page.click("#hset")
    snap("4-settings")
    # #161: defaults: search finds done (on), show done (off).
    # Closed #9 is loaded but hidden until a search or the box.
    if not page.is_checked("#searchdone") or page.is_checked("#showdone"):
        fail("#161 wrong default boxes")
    page.click("#setclose")
    D = "#list li:not([hidden]):has-text('shipped thing')"
    page.wait_for_selector("#list li[data-d]", state="attached")
    if page.query_selector(D):
        fail("#161 done row shown without search")
    page.fill("#sq", "walrus"); page.wait_for_selector(D)
    snap("4b-done-search"); page.fill("#sq", "")
    page.click("#help"); page.click("#hset"); page.check("#showdone"); page.click("#setclose")
    page.wait_for_selector(D); snap("4c-done-list")
    page.click("#help"); page.click("#hset"); page.uncheck("#showdone"); page.uncheck("#searchdone")
    page.click("#setclose"); page.fill("#sq", "walrus")
    if page.query_selector(D):
        fail("#161 search found done with box off")
    page.fill("#sq", ""); page.click("#help"); page.click("#hset"); page.check("#searchdone")
    page.click("#setclose")
    # #209: unread-only switch hides rows
    # without a red dot (all three lists),
    # survives a reload, turns off again.
    V = "li:not(.grp):not([hidden])"
    # earlier steps opened the dot rows (seen):
    # forget that so a red dot shows again
    page.evaluate("""Object.keys(localStorage)
      .filter(k => k.startsWith("seen"))
      .forEach(k => localStorage.removeItem(k))""")
    page.reload()
    page.wait_for_selector("#list li .dot")
    page.click("#unread")
    if page.get_attribute("#unread", "aria-checked") != "true":
        fail("#209 switch not on")
    if page.query_selector(f"#list {V}:not(:has(.dot))"):
        fail("#209 read row still shown")
    if not page.query_selector(f"#list {V}:has(.dot)"):
        fail("#209 unread row hidden")
    snap("4d-unread-only"); page.reload()
    page.wait_for_selector("#list li[data-d]", state="attached")
    if page.get_attribute("#unread", "aria-checked") != "true":
        fail("#209 switch lost on reload")
    page.click("#unread")
    if not page.query_selector(f"#list {V}:not(:has(.dot))"):
        fail("#209 off: read rows not back")
    # #234: clock button -> recents. take-screenshots.sh seeds 120
    # old "in chat" rows; opening #8 (the app's own GET) puts it on
    # top. 10 a page; scrolling to the end loads more, stops at 100.
    # #8, not #4: fake-gh has no issue 4 (502, so never recorded).
    J = ('async()=>{await (await fetch("api/issue/8")).text();'
         'return (await (await fetch("api/recent")).json()).items[0].n}')
    if page.evaluate(J) != 8:
        fail("#234 GET api/issue/8 not recorded first")
    rb = page.locator("#recent").bounding_box()
    if rb["width"] < 44 or rb["height"] < 44:
        fail(f"#234 clock button under 44 px: {rb}")
    if page.get_attribute("#recent", "aria-label") != "Recent issues":
        fail("#234 clock button has no accessible name")
    page.click("#recent")
    if page.get_attribute("#recent", "aria-pressed") != "true":
        fail("#234 clock button not pressed after tap")
    page.wait_for_selector("#recl li button")
    RL = "#recl li"
    if not page.inner_text(f"{RL} >> nth=0").startswith("#8 long"):
        fail("#234 opened issue #8 not first: " + page.inner_text(f"{RL} >> nth=0"))
    if page.is_visible("#list"):
        fail("#234 list still shown under recents")
    n0 = page.locator(RL).count()
    if n0 % 10 or n0 >= 100:
        fail(f"#234 first load not whole pages of 10: {n0}")
    if page.locator(f"{RL} button >> nth=0").bounding_box()["height"] < 44:
        fail("#234 recent row under 44 px")
    snap("4e-recents")
    for _ in range(15):  # scroll to the end until the end text
        page.evaluate("scrollTo(0, document.body.scrollHeight)")
        page.wait_for_timeout(300)
        if page.inner_text("#rend").startswith("End"):
            break
    n1 = page.locator(RL).count()
    if n1 != 100 or "most kept" not in page.inner_text("#rend"):
        fail(f"#234 scroll did not stop at 100: {n1} {page.inner_text('#rend')!r}")
    page.click(f"{RL} button >> nth=0")
    page.wait_for_selector("#modal:not([hidden])")
    if not page.inner_text("#title").startswith("#8"):
        fail("#234 recent row did not open its issue")
    page.click("#close")
    if page.is_visible("#modal") or not page.is_visible("#recv"):
        fail("#726 Back on a History issue did not return to History")
    page.click("#recent")
    if not page.is_visible("#list") or page.is_visible("#recv"):
        fail("#234 second tap did not bring the list back")
    # #726: the phone's Back (side swipe = browser Back) walks the same
    # steps: issue -> History -> list, and never leaves the app.
    app = page.url
    page.click("#recent"); page.wait_for_selector("#recl li button")
    page.click(f"{RL} button >> nth=0")
    page.wait_for_selector("#modal:not([hidden])")
    page.go_back(); page.wait_for_timeout(300)
    if page.url != app or page.is_visible("#modal") or not page.is_visible("#recv"):
        fail(f"#726 browser Back on a History issue: not History ({page.url})")
    snap("4e-recents-back")
    page.go_back(); page.wait_for_timeout(300)
    if page.url != app or page.is_visible("#recv") or not page.is_visible("#list"):
        fail(f"#726 second browser Back did not show the list ({page.url})")
    # #726: the title tap closes History and the sheet in one tick;
    # both history trims must not overshoot and leave the app.
    page.click("#recent"); page.wait_for_selector("#recl li button")
    page.click(f"{RL} button >> nth=0")
    page.wait_for_selector("#modal:not([hidden])")
    page.click("#home", force=True); page.wait_for_timeout(500)
    if page.url != app or not page.is_visible("#list"):
        fail(f"#726 title tap from a History issue left the app ({page.url})")
    # #233: bell -> Updates (seeded in take-screenshots.sh). Groups
    # in order; Done and swipe left hide at once and save after the
    # 5 s Undo window, so Undo sends nothing; swipe right opens.
    ub = page.locator("#upd").bounding_box()
    rb = page.locator("#recent").bounding_box()
    if ub["width"] < 44 or ub["height"] < 44:
        fail(f"#233 bell under 44 px: {ub}")
    if abs(ub["y"] + ub["height"] / 2 - rb["y"] - rb["height"] / 2) > 1:
        fail("#233 bell not in line with the clock")
    # #582: the bell counts approval asks only (#7), not all 6 items
    if page.inner_text("#updn") != "1":
        fail(f"#582 bell count {page.inner_text('#updn')!r}, want 1")
    page.click("#upd")
    page.wait_for_selector(".ucard")
    G = page.eval_on_selector_all(".ugrp", "e=>e.map(s=>s.dataset.g)")
    if G != ["needs-approval", "needs-decision", "ready-to-test",
             "shipped", "fyi"]:
        fail(f"#233 group order {G}")
    if page.is_visible("#list"):
        fail("#233 list still shown under updates")
    if "2 replies" not in page.inner_text('.ucard[data-n="8"]'):
        fail("#233 #8 card does not say 2 replies")
    for b in (".uopen", ".udone", ".uclr"):
        if page.locator(b).first.bounding_box()["height"] < 44:
            fail(f"#233 {b} under 44 px")
    snap("4f-updates")
    posts = []
    page.on("request", lambda r: posts.append(r.post_data or "")
            if r.url.endswith("api/feedread") else None)
    C = '.ucard[data-n="%d"]'
    page.click(C % 5 + " .udone")
    if page.is_visible(C % 5) or not page.is_visible("#utoast"):
        fail("#233 Done did not hide the card and show Undo")
    if page.is_visible('.ugrp[data-g="fyi"]'):
        fail("#233 empty group still shown")
    snap("4g-updates-undo")
    page.click("#uundo")
    if not page.is_visible(C % 5) or posts:
        fail(f"#233 Undo: card back {page.is_visible(C % 5)}, sent {posts}")
    SW = ('([n,dx])=>{const c=document.querySelector(\'.ucard[data-n="\'+n+\'"]\'),'
          'r=c.getBoundingClientRect(),y=r.top+10,x=r.left+r.width/2;'
          'const f=(t,X)=>{const e=new Event(t,{bubbles:true});'
          'Object.defineProperty(e,"touches",{value:X==null?[]:'
          '[{clientX:X,clientY:y}]});c.dispatchEvent(e)};'
          'f("touchstart",x);f("touchmove",x+dx);f("touchend",null)}')
    page.evaluate(SW, [1, -250])
    if page.is_visible(C % 1):
        fail("#233 swipe left did not clear #1")
    page.wait_for_timeout(5600)
    if len(posts) != 1 or '"n":1,' not in posts[0]:
        fail(f"#233 not saved once after 5 s: {posts}")
    page.reload(); page.wait_for_selector("#upd")
    page.wait_for_selector("#updn:text-is('1')")
    page.click("#upd"); page.wait_for_selector(".ucard")
    if page.locator(C % 1).count():
        fail("#233 cleared card came back after reload")
    page.click('.ugrp[data-g="needs-decision"] .uclr')
    if page.inner_text("#utxt") != "2 cleared" or page.is_visible(C % 2):
        fail("#233 Clear all did not hide its group")
    page.click("#uundo")
    page.evaluate(SW, [8, 250])
    page.wait_for_selector("#modal:not([hidden])")
    if not page.inner_text("#title").startswith("#8"):
        fail("#233 swipe right did not open #8")
    page.click("#close"); page.click("#upd")
    if not page.is_visible("#list") or page.is_visible("#updv"):
        fail("#233 second tap did not bring the list back")
    # #563: gsu review deck. api/gsu-* is mocked (no server state).
    # Gestures: up approve, down back, left deny + text box, right
    # question + text box; last card approves only with no blocker.
    steps = [{"id": "7:%d:0000000%d" % (k, k), "n": 7, "k": k, "title": "Fix thing",
              "cmd": "/usr/bin/step %d" % k, "line": "Does thing %d" % k} for k in (1, 2)]
    gans, gcalls = {}, []
    def gplan(r):
        r.fulfill(json={"steps": steps, "answers": gans, "plan": None, "blockers": []})
    def gdec(r):
        d = json.loads(r.request.post_data); gcalls.append(d)
        r.fulfill(json={"ok": True, "n": 7})
    def gok(r):
        gcalls.append({"plan": True}); r.fulfill(json={"ok": True, "plan": {}, "errors": []})
    page.route("**/api/gsu-plan", gplan); page.route("**/api/gsu-decide", gdec)
    page.route("**/api/gsu-plan-ok", gok)
    page.click("#upd"); page.wait_for_selector("#gsubtn:not([hidden])")
    if page.inner_text("#gsubtn") != "Review gsu plan (2 steps)":
        fail(f"#563 bell entry {page.inner_text('#gsubtn')!r}")
    page.click("#gsubtn"); page.wait_for_selector("#deckv .decksum")
    GS = ('([dx,dy])=>{const c=document.querySelector("#deckv .deckc"),x=195,y=400;'
          'const f=(t,X,Y)=>{const e=new Event(t,{bubbles:true});'
          'Object.defineProperty(e,"touches",{value:X==null?[]:[{clientX:X,clientY:Y}]});'
          'c.dispatchEvent(e)};f("touchstart",x,y);f("touchmove",x+dx,y+dy);f("touchend",null)}')
    for b in page.locator("#deckv button").all():
        bb = b.bounding_box()
        if bb["height"] < 44 or bb["x"] < 0 or bb["x"] + bb["width"] > PHONE_W:
            fail(f"#563 deck button {b.inner_text()!r} not 44 px / on screen: {bb}")
    # #957 (walk finding 11, #724): Back and Close (navigation) at
    # least 8 px from Deny/Approve (changes); Close 44 px high.
    dg = page.evaluate("""(() => {const R=e=>e.getBoundingClientRect(),
      q=s=>document.querySelector('#deckv '+s),
      k=R(q('.deckback')),x=R(q('.deckx')),c=[R(q('.deckdeny')),R(q('.deckyes'))],
      gap=(a,b)=>Math.max(b.left-a.right,a.left-b.right,b.top-a.bottom,a.top-b.bottom);
      return [Math.min(...c.map(r=>gap(k,r))),Math.min(...c.map(r=>gap(x,r))),x.height]})()""")
    if dg[0] < 8 or dg[1] < 8 or dg[2] < 44:
        fail("#957 deck: Back gap %.1f (8), Close gap %.1f (8),"
             " Close height %.1f (44)" % tuple(dg))
    snap("20e-gsu-deck-card")
    page.evaluate(GS, [0, -120])  # up = approve, next card
    page.wait_for_selector("text=Step 2 of 2")
    page.evaluate(GS, [0, 120])  # down = back, no request
    page.wait_for_selector("text=Step 1 of 2")
    if "Approved" not in page.inner_text("#deckv .decka") or len(gcalls) != 1:
        fail(f"#563 back lost the answer or sent a request: {gcalls}")
    page.evaluate(GS, [0, -120]); page.wait_for_selector("text=Step 2 of 2")
    page.evaluate(GS, [-120, 0])  # left = deny: text box first, nothing sent
    page.wait_for_selector("text=Why did you deny?")
    if len(gcalls) != 2: fail("#563 deny sent before the reason")
    snap("20f-gsu-deck-deny")
    page.fill("#deckv textarea", "too broad"); page.click("#deckv .deckyes")
    page.wait_for_selector("text=Approve all steps in the gsu plan?")
    if gcalls[2].get("d") != "deny" or gcalls[2].get("text") != "too broad":
        fail(f"#563 deny not sent: {gcalls}")
    page.evaluate(GS, [0, -120])  # last card, step 2 denied: must not approve
    page.wait_for_selector("text=not approved")
    if {"plan": True} in gcalls: fail("#563 plan approved with a denied step")
    snap("20g-gsu-deck-last")
    page.evaluate(GS, [0, 120]); page.wait_for_selector("text=Step 2 of 2")
    page.evaluate(GS, [120, 0])  # right = question
    page.wait_for_selector("text=What is your question?")
    page.fill("#deckv textarea", "why"); page.click("#deckv .deckyes")
    page.wait_for_selector("text=Approve all steps in the gsu plan?")
    if gcalls[-1].get("d") != "question": fail(f"#563 question not sent: {gcalls}")
    page.click("#deckv .deckx"); page.wait_for_selector("#deckv", state="detached")
    page.unroute("**/api/gsu-plan"); page.unroute("**/api/gsu-decide")
    page.unroute("**/api/gsu-plan-ok")
    # #794: unread badge on the chat button for a step-question reply;
    # opening the chat shows that thread (?sid=) and clears the badge.
    csid = "11111111-2222-3333-4444-555555555555"
    unr, seen_calls = {"n": 1, "sid": csid}, []
    page.route("**/api/chat-unread", lambda r: r.fulfill(json=unr))
    page.route("**/api/chat-seen", lambda r: (seen_calls.append(1), r.fulfill(json={"ok": True}))[1])
    page.reload(); page.wait_for_selector("#list li")
    page.wait_for_selector("#chatbadge:not([hidden])")
    if page.inner_text("#chatbadge") != "1":
        fail(f"#794 badge text {page.inner_text('#chatbadge')!r}")
    snap("20h-chat-unread-badge")
    page.click("#chattab"); page.wait_for_selector("#chatframe")
    if "sid=" + csid not in page.get_attribute("#chatframe", "src"):
        fail("#794 chat did not open the step-question thread")
    if page.is_visible("#chatbadge"):
        fail("#794 badge still shown after opening the chat")
    page.wait_for_timeout(600)
    if not seen_calls:
        fail("#794 chat page never told the server the reply was seen")
    snap("20i-chat-thread-opened")
    page.click("#cpmin")
    unr.update({"n": 0, "sid": ""})
    page.unroute("**/api/chat-unread"); page.unroute("**/api/chat-seen")
    # wait for the reload's own list fetch: a late reply would rewrite the
    # cached list and drop the #574 "ok" mark below (race, not a page bug)
    page.reload(); page.wait_for_selector("#list li")
    page.wait_for_load_state("networkidle")
    # #574: Verify review deck. List comes from localStorage "list";
    # api/issue and api/reply are mocked. Order lowest number first,
    # duplicates and cards already sent "Good" left out; up skips
    # (no post), left = problem + text, right = Good / help / text.
    vlist = [{"n": 9, "title": "Nine", "status": "Verify"},
             {"n": 5, "title": "Five", "status": "Verify"},
             {"n": 5, "title": "Five", "status": "Verify", "grp": "x"},
             {"n": 7, "title": "Seven", "status": "Queued"},
             {"n": 8, "title": "Eight", "status": "Verify"}]
    vposts = []
    def vissue(r):
        n = int(re.search(r"/api/issue/(\d+)", r.request.url).group(1))
        r.fulfill(json={"n": n, "comments": [
            {"body": "## How to test\n1. old steps"},
            {"body": "Merged.\n\n## How to test\n1. Open card %d\n2. Tap ok" % n},
            {"body": "user note"}]})
    def vreply(r):
        vposts.append(json.loads(r.request.post_data)); r.fulfill(json={"ok": True})
    VRX = re.compile(r".*/api/issue/\d+\?show=50$")
    vold = page.evaluate('localStorage.getItem("list")')
    page.route(VRX, vissue)
    page.route("**/api/reply", vreply)
    VSET = ('(L)=>{localStorage.setItem("list",JSON.stringify(L));localStorage.setItem("ok8","1");'
            'localStorage.removeItem("ok9");const u=document.getElementById("upd");u.click();u.click();'
            'const b=document.getElementById("vfbtn");const t=b.hidden?"hidden":b.textContent;b.click();return t}')
    vt = page.evaluate(VSET, vlist)
    if vt != "Review Verify cards (2)":
        fail(f"#574 bell entry {vt!r}")
    page.wait_for_selector("text=Card 1 of 2")
    if not page.inner_text("#deckv .deckc b").startswith("#5 "):
        fail("#574 first card not the lowest number")
    page.wait_for_selector("text=Open card 5")
    hs = page.inner_text("#deckv .decksum")
    if not hs.startswith("How to test") or "old steps" in hs or "Exact command" in page.inner_text("#deckv"):
        fail(f"#574 how to test text {hs!r}")
    for b in page.locator("#deckv button").all():
        bb = b.bounding_box()
        if bb["height"] < 44 or bb["x"] < 0 or bb["x"] + bb["width"] > PHONE_W:
            fail(f"#574 deck button {b.inner_text()!r} not 44 px / on screen: {bb}")
    snap("20h-verify-deck-card")
    page.evaluate(GS, [0, -120])  # up = skip, nothing sent
    page.wait_for_selector("text=Card 2 of 2")
    if not page.inner_text("#deckv .deckc b").startswith("#9 ") or vposts:
        fail(f"#574 skip wrong card or posted: {vposts}")
    page.evaluate(GS, [0, 120]); page.wait_for_selector("text=Card 1 of 2")
    page.evaluate(GS, [-120, 0])  # left = problem: text box first
    page.wait_for_selector("text=What went wrong?")
    if vposts: fail("#574 problem sent before the text")
    page.fill("#deckv textarea", "broken"); page.click("#deckv .deckb .deckyes")
    page.wait_for_selector("text=Card 2 of 2")
    if vposts != [{"n": 5, "text": "problem: broken", "token": vposts[0].get("token")}]:
        fail(f"#574 problem post {vposts}")
    page.evaluate(GS, [120, 0])  # right = comment form
    page.wait_for_selector("text=Your comment")
    q = page.locator("#deckv .deckquick")
    if q.count() != 2 or q.nth(0).inner_text() != "Good, this can be closed" or "deckyes" not in q.nth(0).get_attribute("class"):
        fail("#574 comment form: Good (green) must come first")
    snap("20i-verify-deck-comment")
    q.nth(0).click(); page.wait_for_selector("text=All Verify cards seen.")
    if vposts[-1]["n"] != 9 or vposts[-1]["text"] != "Good, this can be closed":
        fail(f"#574 ok post {vposts[-1]}")
    if page.evaluate('localStorage.getItem("ok9")') != "1":
        fail("#574 ok not remembered (card would come back)")
    snap("20j-verify-deck-last")
    page.evaluate(GS, [0, 120]); page.wait_for_selector("text=Card 2 of 2")
    page.evaluate(GS, [120, 0]); page.wait_for_selector("text=Your comment")
    page.fill("#deckv textarea", "where?"); page.locator("#deckv .deckquick").nth(1).click()
    page.wait_for_selector("text=All Verify cards seen.")
    if vposts[-1]["text"] != "I need help testing\nwhere?":
        fail(f"#574 help post {vposts[-1]}")
    page.evaluate(GS, [0, 120]); page.evaluate(GS, [120, 0])
    page.fill("#deckv textarea", "nice"); page.click("#deckv .deckb .deckyes")
    page.wait_for_selector("text=All Verify cards seen.")
    if vposts[-1]["text"] != "nice" or len(vposts) != 4:
        fail(f"#574 free text post {vposts}")
    page.click("#deckv .deckx"); page.wait_for_selector("#deckv", state="detached")
    # empty deck: no Verify cards -> entry hidden; opening says so
    vt = page.evaluate(VSET, [{"n": 7, "title": "Seven", "status": "Queued"}])
    if vt != "hidden": fail(f"#574 entry shown with no Verify cards: {vt!r}")
    page.wait_for_selector("text=No Verify cards to review.")
    page.click("#deckv .deckx"); page.wait_for_selector("#deckv", state="detached")
    page.unroute(VRX); page.unroute("**/api/reply")
    page.evaluate('(v)=>{["ok8","ok9"].forEach(k=>localStorage.removeItem(k));'
                  'if(v==null)localStorage.removeItem("list");else localStorage.setItem("list",v)}', vold)
    # A sent reply redrew #list from the fake list (answered()); a
    # refresh does not redraw when the fetched list equals the cache,
    # so reload: the page draws the restored list, bell view closed.
    page.reload(); page.wait_for_selector("#list li")
    # put #1 back (a lower id is Undo) so the next mode sees all
    page.evaluate('fetch("api/feedread",{method:"POST",headers:{"Content-Type":'
                  '"application/json"},body:JSON.stringify({token:'
                  'document.body.dataset.token,marks:[{n:1,id:0}]})})'
                  '.then(r=>r.status)')
    # #228: a group header is a button: Enter
    # (keyboard) folds its cards, other groups
    # stay; header shows count + marker; the
    # fold survives a reload (re-render); a tap
    # unfolds.
    GB = '#list li.grp[data-g="Queued"]>button'
    QC = "#list li:not(.grp):has-text('old next')"
    NC = "#list li:not(.grp):has-text('needs you')"
    if not page.is_visible(QC):
        fail("#228 card hidden before fold")
    if page.get_attribute(GB, "aria-expanded") != "true":
        fail("#228 header not expanded")
    u0 = page.eval_on_selector(
        GB + ">.gm", "e=>getComputedStyle(e)"
        ".transform")  # expanded marker
    page.focus(GB); page.keyboard.press("Enter")

    def folded(when):
        if page.is_visible(QC):
            fail(f"#228 {when}: card still shown")
        if not page.is_visible(GB):
            fail(f"#228 {when}: header hidden")
        if not page.is_visible(NC):
            fail(f"#228 {when}: other group hid")
        if page.get_attribute(GB, "aria-expanded") != "false":
            fail(f"#228 {when}: aria-expanded")
        t = page.text_content(GB)
        if not re.fullmatch(r"Queued\(\d+\)", t or ""):
            fail(f"#228 {when}: header text {t!r}")
        r = page.eval_on_selector(
            GB + ">.gm", "e=>getComputedStyle(e)"
            ".transform")
        if r == u0:
            fail(f"#228 {when}: no folded marker")
    folded("fold")
    snap("4e-folded-group"); page.reload()
    page.wait_for_selector(GB)
    page.wait_for_timeout(500)  # fetch re-render
    folded("reload")
    page.click(GB)
    if not page.is_visible(QC):
        fail("#228 tap again: card not back")
    if page.get_attribute(GB, "aria-expanded") != "true":
        fail("#228 tap again: aria-expanded")
    # #1110: every load starts with Verify
    # folded, even after a tap opened it;
    # other groups keep their fold; search
    # still shows Verify hits.
    VT = {}

    def vf1(r):
        # A reload cancels an in-flight poll; its
        # fetch then fails ("Response has been
        # disposed"). Skip it, never raise.
        try:
            d = r.fetch().json()
        except Exception:
            try:
                r.abort()
            except Exception:
                pass
            return
        VT.update((i["n"], i["title"]) for i in d)
        # grp too: #4 has an open ask, so the
        # server sends grp "Needs decision" and
        # the app groups by grp before status.
        r.fulfill(json=[dict(i, status="Verify",
                             grp="")
                        if i["n"] == 4 else i
                        for i in d])
    page.route("**/api/list*", vf1)
    VB = '#list li.grp[data-g="Verify"]>button'
    VC = "#list li:not(.grp)[data-n='4']"
    for when in ("fold=[]", "after unfold"):
        if when == "fold=[]":
            page.evaluate('localStorage.setItem("fold","[]")')
        with page.expect_response(
                lambda x: "/api/list" in x.url):
            page.reload()
        try:
            page.wait_for_selector(VB)
        except Exception:
            print("#1110 #list groups:", page.eval_on_selector_all(
                "#list li.grp", "e=>e.map(x=>x.dataset.g)"))
            raise
        page.wait_for_timeout(500)
        if page.get_attribute(VB, "aria-expanded") != "false":
            fail(f"#1110 {when}: Verify not folded")
        if page.is_visible(VC):
            fail(f"#1110 {when}: Verify row shown")
        if page.get_attribute(GB, "aria-expanded") != "true":
            fail(f"#1110 {when}: Queued fold changed")
        if when == "fold=[]":
            snap("4e2-verify-folded")
            page.click(VB)
            if not page.is_visible(VC):
                fail("#1110 tap: Verify row not shown")
    page.fill("#sq", VT[4])
    if not page.is_visible(VC):
        fail("#1110 search hit hidden in folded Verify")
    page.fill("#sq", ""); page.unroute("**/api/list*", vf1)
    # #186: a Now card shows above the pinned block,
    # and its list copy stays hidden until a search.
    def now1(r):
        d = r.fetch().json()
        r.fulfill(json=[dict(i, pin=i["n"] == 1,
                             status="Now" if i["n"] == 4
                             else i["status"]) for i in d])
    page.route("**/api/list*", now1); page.reload()
    page.wait_for_selector("#nowl li:has-text('P0 next')")
    y = page.evaluate("""[document.querySelector(
      "#nowl li:last-child").getBoundingClientRect().top,
      document.querySelector("#pins li")
      .getBoundingClientRect().top]""")
    if not y[0] < y[1]:
        fail("#186 Now not above pins: %r" % y)
    if page.query_selector(
            "#list li:not([hidden]):has-text('P0 next')"):
        fail("#186 Now copy shown in list")
    snap("4e-now-above-pins")
    page.unroute("**/api/list*", now1)
    # #265: claude2 works on #4 -> its Now card and its status block
    # are red with a solid offset shadow; the manager ("claude") block
    # is purple and titled "Manager". Token values per mode.
    def w2(r):
        d = r.fetch().json()
        # #621: the manager block needs a Now card too, else it is red
        # ("no Now card"); card 2 is the manager's here, so its block
        # sits in #nowl above the card, not in #cstat
        r.fulfill(json=[dict(i, status="Now" if i["n"] in (4, 2) else i["status"],
                             w={4: "claude2", 2: "claude"}.get(i["n"], ""))
                        for i in d])
    def st2(r):
        r.fulfill(json={"lines": [], "stop": {"on": False, "since": "",
                  "state": "", "detail": ""}, "blocks": [
            {"name": "claude2", "task": "#4 fixing", "step": "Writing tests",
             "idle": "", "effort": "low"},
            {"name": "claude", "task": "#265 review", "step": "Reading",
             "idle": ""}]})
    page.route("**/api/list*", w2); page.route("**/api/status*", st2)
    page.reload(); page.wait_for_selector("#nowl li[data-w=claude2]")
    page.wait_for_selector(".cb[data-w=claude2]")
    page.wait_for_timeout(1500)  # reload "drop" ends, all rows in place
    g = page.evaluate("""['#nowl li[data-w=claude2]',
      '.cb[data-w=claude2]','.cb[data-w=claude]',
      '#list li:not([data-w])'].map(q=>{var e=document.querySelector(q),
      c=getComputedStyle(e);return [c.backgroundColor,c.boxShadow,
      e.textContent.slice(0,12)]})""")
    red, purple, sh = (("rgb(251, 240, 196)", "rgb(238, 228, 251)",
                        "rgb(122, 92, 0) 3px 3px 0px 0px")
                       if mode == "light" else
                       ("rgb(58, 48, 16)", "rgb(46, 35, 66)",
                        "rgb(217, 180, 58) 3px 3px 0px 0px"))
    if g[0][0] != red or g[0][1] != sh:
        fail("#265 claude2 card not gold + shadow: %r" % g[0])
    if g[1][0] != red or g[1][1] != sh:
        fail("#265 claude2 status block not gold + shadow: %r" % g[1])
    if g[2][0] != purple or not g[2][2].startswith("Manager:"):
        fail("#265 manager block not purple/Manager: %r" % g[2])
    if g[3][0] != "rgba(0, 0, 0, 0)" or g[3][1] != "none":
        fail("#265 plain card colored: %r" % g[3])
    if not g[1][2].startswith("claude2 low:"):
        fail("#2796 claude2 block lacks effort: %r" % g[1][2])
    snap("4f-worker-colors")
    # #376: status lines hide while the search has text (spaces
    # only = empty, like the filter) and come back when cleared.
    # #621: every block sits on its Now card in #nowl here, so #cstat is
    # empty (not visible); check the manager block wherever it sits.
    c = []
    for q in ("   ", "zebra", ""):
        page.fill("#sq", q); c.append(page.is_visible(".cb[data-w=claude]"))
    if c != [True, False, True]:
        fail("#376 status lines on search spaces/text/clear: %r" % c)
    page.unroute("**/api/list*", w2); page.unroute("**/api/status*", st2)
    # #436: pending steps (gsu + deploy) show in the status lines, fit
    # the phone width, and are gone when the list is empty.
    pend = [["gsu 20261214-123456 running -> #436",
             "deploy o/r run 777 in_progress -> no card"]]
    def stp(r):
        r.fulfill(json={"lines": [], "blocks": [], "pending": pend[0],
                        "stop": {"on": False, "since": "", "state": "",
                                 "detail": "", "one": {}}})
    page.route("**/api/status*", stp)
    page.reload(); page.wait_for_selector("#cstat .cb.pend")
    pv = page.evaluate("""(()=>{var e=document.querySelector('#cstat .cb.pend');
      return [e.textContent, e.scrollWidth<=e.clientWidth+1,
      document.documentElement.scrollWidth<=innerWidth]})()""")
    if "gsu 20261214-123456" not in pv[0] or "deploy o/r run 777" not in pv[0] \
            or not pv[1] or not pv[2]:
        fail("#436 pending block text/fit at phone width: %r" % (pv,))
    snap("4g-pending-steps")
    pend[0] = []
    page.reload()
    page.wait_for_selector("#cstat .cb.pend", state="detached")
    page.unroute("**/api/status*", stp)
    # #145 (506), #646: pinned #1 stays in its group; the pin block hides while searching
    # and the search finds it in the list.
    def pin1(r):
        d = r.fetch().json()
        r.fulfill(json=[dict(i, pin=i["n"] == 1) for i in d])
    page.route("**/api/list*", pin1); page.reload()
    page.wait_for_selector("#pins li:has-text('old next')")
    O = "#list li:not([hidden]):has-text('old next')"
    # #646: the pinned card stays in its status group with a
    # "pinned" marker (one list copy, no second duplicate).
    n = len(page.query_selector_all(O))
    if n != 1 or not page.query_selector(O + " .pinm"):
        fail("#646 pinned card in group with marker: %d" % n)
    # #646 (review): behaviour with one pinned Queued card (#1) and a
    # pinned Now card (#4): rows per block, search, counts, drag.
    def cnt(sel):
        t = page.text_content(sel) or ""
        m = re.search(r"\((\d+)\)", t)
        return int(m.group(1)) if m else -1
    QH = '#list li.grp[data-g="Queued"]>button'
    NH = "#nowl li.grp>button"
    def pin14(r):
        d = r.fetch().json()
        r.fulfill(json=[dict(i, pin=i["n"] in (1, 4), q=i["n"] == 1,
                             status="Now" if i["n"] == 4 else i["status"])
                        for i in d])
    def pinq(on):
        def h(r):
            d = r.fetch().json()
            r.fulfill(json=[dict(i, pin=on and i["n"] == 1,
                                 q=i["n"] == 1,
                                 status="Now" if i["n"] == 4
                                 else i["status"]) for i in d])
        return h
    page.unroute("**/api/list*", pin1)
    h0 = pinq(False); page.route("**/api/list*", h0); page.reload()
    page.wait_for_selector(QH)
    q0 = cnt(QH); n0 = cnt(NH)
    page.unroute("**/api/list*", h0)
    h1 = pinq(True); page.route("**/api/list*", h1); page.reload()
    page.wait_for_selector("#pins li:has-text('old next')")
    if len(page.query_selector_all(
            "#pins li:not([hidden]):has-text('old next')")) != 1:
        fail("#646 not exactly one visible row in Pinned")
    if len(page.query_selector_all(O)) != 1:
        fail("#646 not exactly one visible row in Queued")
    if cnt(QH) != q0 or cnt(NH) != n0 or q0 < 1:
        fail("#646 counts: Queued %r->%r Now %r->%r"
             % (q0, cnt(QH), n0, cnt(NH)))
    if not page.query_selector(O + " .drg"):
        fail("#646 drag handle missing on the list copy")
    if page.query_selector("#pins li .pinm"):
        fail("#646 pinned marker shown in the Pinned block")
    # pin button works from the list copy (unpin there)
    if not page.query_selector(O + " .pin"):
        fail("#646 pin button missing on the list copy")
    page.unroute("**/api/list*", h1)
    page.route("**/api/list*", pin14); page.reload()
    page.wait_for_selector("#nowl li:has-text('P0 next')")
    if page.query_selector(
            "#list li:not([hidden]):has-text('P0 next')"):
        fail("#646 pinned Now card: list copy shown")
    page.fill("#sq", "P0 next")
    page.wait_for_selector("#list li:not([hidden]):has-text('P0 next')")
    m = len(page.query_selector_all(
        "#list li:not([hidden]):not(.grp):has-text('P0 next')"))
    if m != 1:
        fail("#646 search 'P0 next': %d matches, want 1" % m)
    page.fill("#sq", "")
    page.unroute("**/api/list*", pin14)
    page.route("**/api/list*", pin1); page.reload()
    page.wait_for_selector("#pins li:has-text('old next')")
    page.fill("#sq", "old next"); page.wait_for_selector(O)
    if len(page.query_selector_all(
            "#list li:not([hidden]):not(.grp):has-text('old next')")) != 1:
        fail("#646 search 'old next': not exactly one match")
    if not page.is_hidden("#pins"):
        fail("#145 pin block shown while searching")
    snap("4d-pin-search"); page.fill("#sq", "")
    page.wait_for_selector("#pins li:has-text('old next')")
    # #145 (508): a pin tap shows at once (before the server answers)
    # and is undone when the server says no.
    held = []
    page.route("**/api/pin", lambda r: held.append(r))
    B = "#pins li:has-text('old next') button.pin"
    page.click(B)
    page.wait_for_selector(B + ".busy")  # no eval (CSP0)
    b = page.eval_on_selector(B, "e=>[e.classList.contains('on'),"
                              "e.getAttribute('aria-pressed')]")
    if b != [False, "false"]:
        fail("#145 pin tap not shown at once: %r" % (b,))
    snap("4e-pin-busy")
    for _ in range(50):
        if held:
            break
        page.wait_for_timeout(100)
    if not held:
        fail("#145 pin request not sent")
    held[0].fulfill(status=500, json={"error": "boom"})
    page.wait_for_selector("#cstat:has-text('pin failed')")
    b = page.eval_on_selector(B, "e=>[e.classList.contains('on'),"
                              "e.classList.contains('busy')]")
    if b != [True, False]:
        fail("#145 failed pin not undone: %r" % (b,))
    page.unroute("**/api/pin")
    page.unroute("**/api/list*", pin1); page.reload()
    page.wait_for_selector("#list li")
    # #253: pin button on the issue page. A tap shows at once, sends
    # {n:2, on:true}; after the OK the page redraws from the issue
    # data (now pinned): a fresh button, on and not busy.
    page.click("#list li:not(.grp):has-text('needs you')")
    M = "#mpin button.pin"
    page.wait_for_selector(M + ":not(.on)")
    # The page may redraw the row right after it appears; a 0x0 box is
    # that transient state, so measure again for up to 3 s (a pin that
    # really is < 44 px stays small and still fails).
    for _ in range(30):
        r = page.eval_on_selector(M, "e=>{const r=e.getBoundingClientRect();"
                                  "return [r.width,r.height]}")
        if min(r) >= 44:
            break
        page.wait_for_timeout(100)
    if min(r) < 44:  # ux-principles: tap targets >= 44 px
        fail("#253 issue page pin smaller than 44 px: %r" % (r,))
    held = []
    page.route("**/api/pin", lambda r: held.append(r))
    page.click(M)
    page.wait_for_selector(M + ".on.busy")
    for _ in range(50):
        if held:
            break
        page.wait_for_timeout(100)
    if not held:
        fail("#253 issue page pin request not sent")
    else:
        sent = held[0].request.post_data_json
        if sent.get("n") != 2 or sent.get("on") is not True:
            fail("#253 issue page pin sent %r" % sent)
        # #378: data fetched once, before the route (no route.fetch)
        pinned = route_issue(page, base, 2,
                             lambda d: d.__setitem__("pin", True))
        held[0].fulfill(json={"ok": True})
        try:
            page.wait_for_selector(M + ".on:not(.busy)", timeout=7000)
        except Exception:
            fail("#253 issue page did not redraw as pinned")
        b = page.eval_on_selector(M, "e=>[e.title,"
                                  "e.getAttribute('aria-pressed')]")
        if b != ["Unpin", "true"]:
            fail("#253 issue page pin after redraw: %r" % (b,))
        snap("4g-issue-pin")
        page.unroute("**/api/issue/2*", pinned)
    page.unroute("**/api/pin")
    # #577: the priority chip is a menu. #2 has no field (P3). Same
    # value sends nothing; P1 sends {n:2, p:"P1"}; a 44 px target.
    sel = page.locator("#mp")
    sel.wait_for(state="visible")
    r = page.eval_on_selector("#mp", "e=>{const r=e.getBoundingClientRect();"
                              "return [r.width,r.height,e.value,e.disabled]}")
    if min(r[:2]) < 44 or r[2] != "3" or r[3]:
        fail("#577 priority menu: %r" % (r,))
    sent = []
    page.route("**/api/prio", lambda rt: (sent.append(rt.request.post_data_json),
                                          rt.fulfill(json={"ok": True})))
    sel.select_option("3"); sel.select_option("1")
    for _ in range(50):
        if sent:
            break
        page.wait_for_timeout(100)
    if len(sent) != 1 or sent[0].get("n") != 2 or sent[0].get("p") != "P1":
        fail("#577 priority menu sent %r" % (sent,))
    # #724: Back (x) and the priority chip: 48 px each, 8 px apart
    # (WCAG 2.5.8 spacing; a tap meant for Back must not change P).
    g = page.evaluate("()=>{const a=document.querySelector('#close')."
                      "getBoundingClientRect(),b=document.querySelector("
                      "'#mp').getBoundingClientRect();return [a.width,"
                      "a.height,b.top-a.bottom,b.left-a.right]}")
    if min(g[:2]) < 48 or max(g[2:]) < 8:
        fail("#724 Back (x) %rx%r, gap below %r, right %r" % tuple(g))
    snap("4h-issue-priority")
    page.unroute("**/api/prio")
    page.click("#back"); page.wait_for_selector("#list li")
    # #86: search bar always there; "zebra" is only in #4's text (body).
    page.fill("#sq", "zebra"); snap("5-search")
    shown = page.evaluate("[...document.querySelectorAll('#list li:not([hidden]):not(.grp)')].map(l=>l.textContent)")
    if len(shown) != 1 or "#4 " not in shown[0]:
        fail("body search failed: %r" % shown)
    page.fill("#sq", "")
    page.goto(base + "/chat"); snap("6-chat")
    # #136: after a reload the conversation stays, updates sit
    # between the turns by time (ts), not all piled at the end.
    sid = "13613613-6136-4136-8136-136136136136"
    hist = {"turns": [{"q": "Q1", "a": "A1", "ts": 100},
                      {"q": "Q2", "a": "A2", "ts": 300}], "total": 2}
    upd = {"events": [{"at": "x", "text": "UOLD", "ts": 200},
                      {"at": "y", "text": "UNEW", "ts": 400}]}
    page.route("**/api/chat/history/" + sid,
               lambda r: r.fulfill(json=hist))
    page.route("**/api/chat/updates/" + sid,
               lambda r: r.fulfill(json=upd))
    page.evaluate("localStorage.setItem('sid','%s')" % sid)
    page.goto(base + "/chat")
    got = []
    for _ in range(50):
        got = page.evaluate("[...document.querySelectorAll("
                            "'#chatlog .c')].map(d=>d.textContent)")
        if len(got) >= 6:
            break
        page.wait_for_timeout(100)
    page.wait_for_timeout(1000)  # poll() runs next: no duplicates
    got = page.evaluate("[...document.querySelectorAll("
                        "'#chatlog .c')].map(d=>d.textContent)")
    want = ["Q1", "A1", "UOLD", "Q2", "A2", "UNEW"]
    if len(got) != 6 or not all(w in g for w, g in zip(want, got)):
        fail("#136 reload order wrong: %r" % got)
    snap("6b-chat-reload")
    chat_bg = page.evaluate("getComputedStyle(document.querySelector("
                            "'#chatlog .c.claude')).backgroundColor")
    page.unroute("**/api/chat/history/" + sid)
    page.unroute("**/api/chat/updates/" + sid)
    page.evaluate("localStorage.removeItem('sid')")
    # #182: text boxes stay >= 16 px (iOS zooms below that).
    page.goto(base + "/"); page.wait_for_selector("#list li")
    f = page.evaluate("getComputedStyle(document."
                      "getElementById('sq')).fontSize")
    if float(f[:-2]) < 16:
        fail("#182 search box size: %r" % f)
    # #182: slider override applies, survives a reload; the
    # button goes back to the default size and forgets it.
    page.click("#help"); page.click("#hset")
    page.evaluate("""(r=>{r.value=21;r.dispatchEvent(
      new Event('input'))})(document.getElementById('textsize'))""")
    snap("4b-text-size")
    page.reload(); page.wait_for_selector("#list li")
    f = page.evaluate("""[getComputedStyle(document.body).fontSize,
      document.getElementById('textsize').value]""")
    if f != ["21px", "21"]:
        fail("#182 slider size wrong: %r" % f)
    page.click("#help"); page.click("#hset")
    # #217: reset is a full-size outline button, links one per row
    r = page.evaluate("""(g=>{let t=g('tsreset'),a=g('actlink'),
      l=g('livelink'),b=x=>x.getBoundingClientRect();return [
      getComputedStyle(t).fontSize==getComputedStyle(document.body)
      .fontSize,b(t).height,b(a).height,b(l).height,
      b(l).top>=b(a).bottom-1]})(id=>document.getElementById(id))""")
    if not (r[0] and min(r[1:4]) >= 44 and r[4]):
        fail(f"#217 settings reset/links crowded: {r}")
    page.click("#tsreset")
    f = page.evaluate("""[getComputedStyle(document.body).fontSize,
      localStorage.getItem('textsize')]""")
    if f != ["17px", None]:
        fail("#182 reset wrong: %r" % f)
    page.click("#setclose")
    # #95: list made tall so it scrolls; button must appear, then
    # a tap must bring the page back to the top.
    page.goto(base + "/"); page.wait_for_selector("#list li")
    page.evaluate("document.body.style.minHeight='3000px';scrollTo(0,800)")
    page.wait_for_selector("#totop:not([hidden])"); snap("7-totop")
    # #266: on the list, 0.5in (48 CSS px) higher than the old
    # 1.5em spot, label + arrow 2pt (8/3 px) bigger than before.
    # Baseline is the button's own font, not the body's: a button
    # gets the browser's default font size (13.33px in Chromium),
    # it does not inherit the 17px body font.
    g = page.evaluate("""(()=>{var b=document.querySelector('#totop'),
      f=parseFloat(getComputedStyle(b).fontSize);
      return [innerHeight-b.getBoundingClientRect().bottom-1.5*f,
      b.querySelector('svg').getBoundingClientRect().width/1.2-f,
      parseFloat(getComputedStyle(b.querySelector('span')).fontSize)-f]})()""")
    if abs(g[0] - 48) > 1 or abs(g[1] - 8 / 3) > .2 or abs(g[2] - 8 / 3) > .2:
        fail("#266 back-to-top offset/size wrong: %r" % g)
    page.click("#totop")
    # wait_for_function evals a string: the app's CSP blocks that.
    for _ in range(50):
        if page.evaluate("scrollY") == 0:
            break
        page.wait_for_timeout(100)
    else:
        fail("back-to-top did not reach the top")
    # #255 v2: one block per Claude, 2 static rows; the long row is
    # cut with "..." (text wider than its box, nothing moves); text
    # .9em. v3: Settings "Expand status rows" is ON by default (no
    # saved value), so all text shows on load; a tap still folds to
    # 2 rows and back. OFF: 2 rows on load (and after reload), tap
    # still opens. ON again: open at once.
    # #504, #641: the alarm chip is the first thing on the Stop all
    # row (left), not in #cstat; the buttons stay on that row and
    # on screen at phone width.
    page.evaluate("scrollTo(0,0)"); page.wait_for_selector("#cstat .cb:not(.alarm)")
    page.wait_for_timeout(1500)
    a = page.evaluate("""(() => {var b=document.querySelector('#stopbar'),
      f=b&&b.firstElementChild,k=b&&b.querySelector('button'),
      fr=f.getBoundingClientRect(),kr=k.getBoundingClientRect();
      return [f.matches('.alarm'), f.textContent.slice(0, 7),
        !!document.querySelector('#cstat .alarm'),
        fr.right <= kr.left,
        [...b.querySelectorAll('button')].every(x =>
          x.getBoundingClientRect().right <= innerWidth &&
          Math.abs(x.getBoundingClientRect().top - kr.top) < 2)]})()""")
    if a != [True, "Router ", False, True, True]:
        fail("#641 alarm chip not left on the Stop all row: %r" % a)
    ck = """(() => {var S=document.querySelector('#cstat'),R=[...S.querySelectorAll('.cb:not(.alarm) .cr')];
      return [S.querySelectorAll('.cb:not(.alarm)').length, R.length,
        R.map(r=>r.scrollWidth>r.clientWidth),
        R.map(r=>getComputedStyle(r).textOverflow),
        R.map(r=>r.getBoundingClientRect().height),
        S.getAttribute('aria-expanded'),
        document.getAnimations().filter(a=>S.contains(a.effect&&a.effect.target)).length,
        parseFloat(getComputedStyle(S).fontSize)/parseFloat(getComputedStyle(document.body).fontSize),
        localStorage.getItem('cexp')]})()"""
    g = page.evaluate(ck); snap("7d-status-open")
    if (g[0] != 1 or g[1] != 2 or g[2] != [False, False] or g[5] != "true"
            or g[6] != 0 or abs(g[7] - .9) > .01 or g[8] is not None):
        fail("#255 v3 default not expanded: %r" % g)
    hopen = g[4][1]
    page.click("#cstat"); page.wait_for_timeout(200)
    g = page.evaluate(ck); snap("7c-status-cut")
    if (g[2] != [False, True] or g[3] != ["ellipsis", "ellipsis"]
            or g[5] != "false" or not hopen > 2 * g[4][1]):
        fail("#255 tap did not fold to 2 rows: %r" % g)
    h2 = g[4][1]
    page.click("#cstat"); page.wait_for_timeout(200)
    g = page.evaluate(ck)
    if g[5] != "true" or g[2][1] or not g[4][1] > 2 * h2:
        fail("#255 second tap did not open: %r" % g)
    def cexp(on):
        page.click("#help"); page.click("#hset")
        (page.check if on else page.uncheck)("#cexp"); page.click("#setclose")
        page.wait_for_timeout(200)
    cexp(False); g = page.evaluate(ck)
    if g[5] != "false" or not g[2][1] or g[8] != "0":
        fail("#255 v3 setting off did not fold: %r" % g)
    page.reload(); page.wait_for_selector("#cstat .cb:not(.alarm)"); page.wait_for_timeout(300)
    # the reload drops the tall body from #95; the scroll tests below need it
    page.evaluate("document.body.style.minHeight='3000px'")
    g = page.evaluate(ck)
    if g[5] != "false" or not g[2][1] or g[4][1] > h2 + 1:
        fail("#255 v3 off: not 2 rows after reload: %r" % g)
    page.click("#cstat"); page.wait_for_timeout(200)
    g = page.evaluate(ck)
    if g[5] != "true" or g[2][1]:
        fail("#255 v3 off: tap did not open: %r" % g)
    page.click("#cstat"); page.wait_for_timeout(200)
    cexp(True); g = page.evaluate(ck)
    if g[5] != "true" or g[2][1] or g[8] != "1":
        fail("#255 v3 setting on did not open: %r" % g)
    # #250: Stop all. Red button (44px), confirm first, busy at once,
    # then the poll shows "Paused since" + Resume; Resume undoes it.
    sb = """(() => {var b=document.querySelector('#stopbar button'),r=b.getBoundingClientRect();
      return [b.textContent, getComputedStyle(b).backgroundColor, r.height,
        document.querySelector('#stopbar').className,
        document.querySelector('#cstat').getAttribute('aria-expanded')]})()"""
    g = page.evaluate(sb)
    if g[0] != "Stop all" or g[1] != "rgb(163, 32, 32)" or g[2] < 44:
        fail("#250 stop button: %r" % g)
    # #322: the bar sits above the search bar, outside the status block
    pos = page.evaluate("""(() => {var b=document.querySelector('#stopbar'),
      s=document.querySelector('#sbar');
      return [b.getBoundingClientRect().bottom <= s.getBoundingClientRect().top,
        !!b.closest('#cstat')]})()""")
    if pos != [True, False]:
        fail("#322 stop bar must be above the search bar: %r" % pos)
    # #641: the icon row (#ubar) sticks right under the search bar
    page.evaluate("scrollTo(0,1500)"); page.wait_for_timeout(300)
    u = page.evaluate("""(() => {var u=document.querySelector('#ubar').getBoundingClientRect(),
      s=document.querySelector('#sbar').getBoundingClientRect();
      return [scrollY > 0, Math.abs(u.top - s.bottom) < 2,
        u.bottom > 0 && u.top < innerHeight / 2,
        getComputedStyle(document.querySelector('#ubar')).position]})()""")
    snap("4e-ubar-sticky"); page.evaluate("scrollTo(0,0)")
    if u != [True, True, True, "sticky"]:
        fail("#641 icon row not sticky under the search bar: %r" % u)
    page.evaluate("scrollTo(0,0)")
    seen = []
    page.once("dialog", lambda d: (seen.append(d.message), d.dismiss()))
    page.click("#stopbar button"); page.wait_for_timeout(300)
    if seen != ["Stop every Claude now?"] or page.evaluate(sb)[0] != "Stop all":
        fail("#250 cancel must do nothing: %r %r" % (seen, page.evaluate(sb)))
    page.once("dialog", lambda d: d.accept())
    page.click("#stopbar button"); page.wait_for_timeout(100)
    g = page.evaluate(sb)
    if g[0] != "Stopping..." or g[4] != "true":  # #255 v3: open by default
        fail("#250 not busy at once (or tap opened the lines): %r" % g)
    page.wait_for_selector("#stopbar.on", timeout=15000)
    g = page.evaluate(sb); snap("7e-stop-all-paused")
    # #680: the chip has the full row above Resume; no mid-word breaks
    ch = page.evaluate("""(() => {var a=document.querySelector('#stopbar .alarm');
      if(!a) return null; var b=document.querySelector('#stopbar button');
      return [a.getBoundingClientRect().bottom <= b.getBoundingClientRect().top + 1,
        getComputedStyle(a.querySelector('.cr')).overflowWrap,
        a.scrollWidth <= a.clientWidth + 1]})()""")
    if ch is not None and ch != [True, "break-word", True]:
        fail("#680 alarm chip layout at phone width: %r" % ch)
    t = page.inner_text("#stopbar span")
    if g[0] != "Resume" or not t.startswith(("Paused since ", "Stopped ")):
        fail("#250 paused view: %r %r" % (g, t))
    page.click("#stopbar button")
    page.wait_for_selector("#stopbar:not(.on)", timeout=15000)
    if page.evaluate(sb)[0] != "Stop all":
        fail("#250 resume did not return: %r" % page.evaluate(sb))
    # #313: busy rows show the last activity time; an idle Claude has
    # a Wake button (44 px): busy at once, "Wake sent" on 202, retry on
    # an error, and the tap does not fold the status area.
    def st3(r):
        r.fulfill(json={"lines": [], "stop": {"on": False, "since": "",
                  "state": "", "detail": ""}, "blocks": [
            {"name": "claude", "task": "#313 review", "step": "Reading",
             "idle": "", "at": "14:05"},
            {"name": "claude3", "task": "", "step": "", "idle": "12:40",
             "at": "12:40", **woke}]})
    held = []
    woke = {}  # #826: after the 202 the server sends b.wake
    page.route("**/api/status*", st3)
    page.route("**/api/wake", lambda r: held.append(r))
    # no reload (it would reset the long list the scroll checks need):
    # the 5 s poll (live -> usage -> cstat) redraws on new data
    page.wait_for_selector("#cstat .cb[data-w=claude3] .wkb", timeout=15000)
    wk = """(() => {var b=document.querySelector('#cstat .wkb');return [b.textContent,
      b.disabled, b.getBoundingClientRect().height,
      document.querySelector('#cstat .cb[data-w=claude]').textContent.slice(0,16),
      document.querySelectorAll('#cstat .wkb').length,
      document.querySelector('#cstat').getAttribute('aria-expanded')]})()"""
    g = page.evaluate(wk); snap("7f-wake-header")
    if g[0] != "Wake" or g[2] < 44 or g[3] != "Manager (14:05):" or g[4] != 1:
        fail("#313 header: %r" % g)
    page.click("#cstat .wkb"); page.wait_for_timeout(100)
    g = page.evaluate(wk)
    if g[0] != "Waking..." or not g[1] or g[5] != "true":
        fail("#313 not busy at once (or tap folded): %r" % g)
    for _ in range(20):
        if held:
            break
        page.wait_for_timeout(100)
    if not held:
        fail("#313 no wake request")
    held.pop().fulfill(status=429, json={"error": "wait 30 s"})
    page.wait_for_timeout(200); g = page.evaluate(wk)
    if g[0] != "Failed (429), retry" or g[1]:
        fail("#313 error not shown / not retryable: %r" % g)
    page.click("#cstat .wkb")
    for _ in range(20):
        if held:
            break
        page.wait_for_timeout(100)
    if not held:
        fail("#313 no second wake request")
    # #826: the server now reports the wake in /api/status
    woke["wake"] = "Wake sent, waiting for the router"
    held.pop().fulfill(status=202, json={"ok": True})
    # #826: the state lives on the server; wait for the row text
    page.wait_for_selector("#cstat .cb[data-w=claude3] .wkr", timeout=15000)
    g = page.evaluate("""(() => {var c=document.querySelector(
      '#cstat .cb[data-w=claude3]');var w=c.querySelector('.wkr');
      return [w&&w.textContent,c.querySelectorAll('.wkb').length]})()""")
    snap("7g-wake-sent")
    if g != ["Wake sent, waiting for the router", 0]:
        fail("#313 sent state: %r" % g)
    # #330: a red square X on the right of every row; asks first (names
    # the Claude), busy at once, sends the name; a stopped row says so
    # and offers Resume instead.
    held2 = []
    page.route("**/api/stop-one", lambda r: held2.append(r))
    rs = """(() => {var b=document.querySelector('#cstat .cb[data-w=claude3] .rsb'),
      r=b.getBoundingClientRect(),c=document.querySelector('#cstat .cb[data-w=claude3]').getBoundingClientRect();
      var q=getComputedStyle(b,'::before');
      return [q.content,r.width,r.height,c.right-r.right,
      q.backgroundColor,document.querySelectorAll('#cstat .rsb').length,
      b.disabled,q.backgroundSize]})()"""
    g = page.evaluate(rs); snap("7h-row-stop-button")
    if g[0] != '""' or g[1] < 44 or g[2] < 44 or g[3] > 12 or g[4] == "rgba(0, 0, 0, 0)" or g[5] != 2:
        fail("#330 row stop button: %r" % g)
    # #644: the white bars stop short of the top and bottom edges
    # (Material pause: 14 of 24 units tall = 58.3%).
    if g[7] != "100% 58.3%":
        fail("#644 pause bars must not reach the square's edges: %r" % g[7])
    seen2 = []
    page.once("dialog", lambda d: (seen2.append(d.message), d.dismiss()))
    page.click("#cstat .cb[data-w=claude3] .rsb"); page.wait_for_timeout(300)
    if seen2 != ["Stop claude3 now?"] or held2:
        fail("#330 cancel must do nothing: %r %r" % (seen2, held2))
    page.once("dialog", lambda d: d.accept())
    page.click("#cstat .cb[data-w=claude3] .rsb"); page.wait_for_timeout(100)
    if not page.evaluate(rs)[6] or page.evaluate("document.querySelector('#cstat').getAttribute('aria-expanded')") != "true":
        fail("#330 not busy at once (or tap folded the status area)")
    for _ in range(20):
        if held2:
            break
        page.wait_for_timeout(100)
    if not held2 or '"name": "claude3"' not in held2[0].request.post_data.replace('":"', '": "'):
        fail("#330 no stop request with the name: %r" % [h.request.post_data for h in held2])
    held2.pop().fulfill(status=202, json={"ok": True})
    def st4(r):
        r.fulfill(json={"lines": [], "stop": {"on": False, "since": "", "state": "",
                  "detail": "", "one": {"claude3": {"since": "12:41", "by": "user1", "when": "Dec 16 2:31 PM", "state": "stopped",
                  "detail": ""}}}, "blocks": [
            {"name": "claude", "task": "#313 review", "step": "Reading",
             "idle": "", "at": "14:05"},
            {"name": "claude3", "task": "", "step": "", "idle": "12:40",
             "at": "12:40"}]})
    page.route("**/api/status*", st4)
    page.wait_for_selector("#cstat .cb[data-w=claude3] .rsb.res", timeout=15000)
    g = page.evaluate("""[document.querySelector('#cstat .cb[data-w=claude3]').textContent,
      document.querySelectorAll('#cstat .cb[data-w=claude3] .wkb').length]"""); snap("7i-row-stopped")
    if "claude3: stopped by user1 at Dec 16 2:31 PM" not in g[0] or "Resume" not in g[0] or g[1] != 0:
        fail("#330 stopped row: %r" % g)
    page.unroute("**/api/status*", st4); page.unroute("**/api/stop-one")
    page.unroute("**/api/status*", st3); page.unroute("**/api/wake")
    # back to the real status (one busy block, no Wake), in place
    page.wait_for_selector("#cstat .wkb", state="detached", timeout=15000)
    # #214: by default title, links and search stay stacked on
    # screen when scrolling down; "Hide search bar while scrolling
    # down" (Settings) brings back #175.
    hdr = """[document.querySelector('body.list h1').getBoundingClientRect().top,
      document.querySelector('body.list h1').getBoundingClientRect().bottom,
      document.querySelector('#links').getBoundingClientRect().top,
      document.querySelector('#links').getBoundingClientRect().bottom,
      document.querySelector('#sbar').getBoundingClientRect().top,
      document.querySelector('#totop').className,
      document.querySelector('#sbar').getBoundingClientRect().bottom,
      document.querySelector('#cstat').getBoundingClientRect().top,
      document.querySelector('#usage').getBoundingClientRect().top,
      document.querySelector('#usage').getBoundingClientRect().bottom,
      document.querySelector('#usage').textContent.length,
      document.querySelector('#approve').offsetHeight]"""
    page.evaluate("scrollTo(0,1200)"); page.wait_for_timeout(300)
    page.evaluate("scrollTo(0,1600)"); page.wait_for_timeout(300)
    g = page.evaluate(hdr); snap("7a-float-down")
    if (abs(g[0]) > 1 or abs(g[2] - g[1]) > 2 or g[5] == "wide"):
        fail("#214 float on scroll down wrong: %r" % g)
    # #446: the usage + resource line is pinned too: right under the
    # links row (not over it), search bar right under it, on screen.
    # #844: the fake deploy keeps the Approve bar (g[11] px) between
    # links and usage, so usage starts g[11] px under the links.
    # With no deploy waiting the bar is 0 px (g[11] == 0), so this
    # is exactly the old #446 check; the bar only adds its height.
    if (g[10] < 10 or abs(g[8] - g[3] - g[11]) > 2 or abs(g[4] - g[9]) > 2
            or g[8] > PHONE_H):
        fail("#446 usage line not pinned under links: %r" % g)
    # #400 (was #251): status lines no longer float; working ones sit
    # on their Now card, idle ones in plain flow in #cstat.
    ps = page.evaluate("getComputedStyle(document.querySelector('#cstat')).position")
    if ps == "sticky" or ps == "fixed":
        fail("#400 status lines must not float: %r" % ps)
    page.evaluate("scrollTo(0,0)"); page.wait_for_timeout(300)
    page.click("#help"); page.click("#hset"); page.check("#shide"); page.click("#setclose")
    if page.evaluate("localStorage.getItem('shide')") != "on":
        fail("#214 shide setting not saved")
    # #175 (setting on): down hides search under the sticky title;
    # up brings it back below the links and widens back-to-top.
    page.evaluate("scrollTo(0,1200)"); page.wait_for_timeout(300)
    page.evaluate("scrollTo(0,1600)"); page.wait_for_timeout(300)
    g = page.evaluate("""[document.querySelector('body.list h1').getBoundingClientRect().top,
      document.querySelector('#sbar').getBoundingClientRect().bottom,
      document.querySelector('#totop').className,
      document.querySelector('#links').getBoundingClientRect().bottom,
      document.querySelector('#cstat').getBoundingClientRect().top]""")
    if abs(g[0]) > 1 or g[1] > 0 or g[2] == "wide":
        fail("#175 scroll down wrong: %r" % g)
    page.evaluate("scrollTo(0,1400)"); page.wait_for_timeout(300)
    g = page.evaluate("""[document.querySelector('#links').getBoundingClientRect().bottom,
      document.querySelector('#sbar').getBoundingClientRect().top,
      document.querySelector('#totop').getBoundingClientRect().width,
      document.querySelector('#usage').getBoundingClientRect().bottom]""")
    snap("7b-scroll-up")
    # #446: search sits under the usage line (which sits under links)
    if abs(g[1] - g[3]) > 2 or g[2] < 80:
        fail("#175 scroll up wrong: %r" % g)
    page.evaluate("localStorage.removeItem('shide')")
    page.evaluate("scrollTo(0,0)"); page.wait_for_timeout(300)
    # (after #214/#175: the reloads below reset the page height)
    # #844: waiting deploys float at the top under title and links;
    # the usage and search rows sit below the bar (moved by --ah) and
    # stay tappable; reachable while scrolled, tall bar capped at 30%
    base_top = None  # first card top with no waiting deploy
    for n in (0, 1, 3):
        runs = [{"name": "deploy %d" % i, "url": "https://example.test/run/%d" % i}
                for i in range(n)]
        # bind runs here: a (route, request) handler would turn a
        # second lambda parameter into the Request object
        page.route("**/api/approvals", (lambda rs: lambda r: r.fulfill(json=rs))(runs))
        # approve() is private to the app's IIFE: load() calls it
        # the main context seeds sopen=1 (status block open): fold it
        # for the first-card measure, restore it after
        page.evaluate("localStorage.setItem('sopen','0')")
        page.goto(base + "/"); page.wait_for_selector("#list li"); page.wait_for_timeout(400)
        # at the top first: #956 first card, minus the bar height
        f = page.evaluate("""(() => {var q=function(s){return document.querySelector(s)},
          L=q('#list li:not(.grp)'),N=q('#nowl li'),F=N&&N.offsetParent?N:L;
          return F.getBoundingClientRect().top-q('#approve').offsetHeight})()""")
        # the bar is out of the flow: the cards sit exactly its height lower
        # than with no deploy (the absolute 300 px is the #956 check on main)
        if n == 0:
            base_top = f
            page.evaluate("localStorage.setItem('sopen','1')")
            continue
        if abs(f - base_top) > 4:
            fail("#844 with %d waiting deploy(s): first card top minus bar is %.0f px, %.0f without a deploy" % (n, f, base_top))
        page.evaluate("localStorage.setItem('sopen','1')")
        # #usage and the search box are not covered by the bar
        c = page.evaluate("""(() => {return ['usage','sq'].map(function(i){
          var r=document.getElementById(i).getBoundingClientRect(),
          e=document.elementFromPoint(r.left+r.width/2,r.top+r.height/2);
          return !!e&&(e.id==i||document.getElementById(i).contains(e))})})()""")
        if c != [True, True]:
            fail("#844 bar with %d run(s) covers #usage/#sq at the top: %r" % (n, c))
        page.evaluate("document.body.style.minHeight='3000px';scrollTo(0,800)"); page.wait_for_timeout(300)
        a = page.evaluate("""(() => {var A=document.querySelector('#approve').getBoundingClientRect(),
          bs=[...document.querySelectorAll('#approve button')].map(b=>b.getBoundingClientRect().height),
          lk=document.querySelector('#links').getBoundingClientRect(),
          us=document.querySelector('#usage').getBoundingClientRect(),
          sb=document.querySelector('#sbar').getBoundingClientRect(),
          hp=document.querySelector('#help').getBoundingClientRect(),
          e=document.elementFromPoint(hp.left+hp.width/2,hp.top+hp.height/2);
          return [getComputedStyle(document.querySelector('#approve')).position,
            Math.abs(A.top - lk.bottom) <= 2 && A.bottom < innerHeight,
            Math.min(...bs) >= 44, A.height <= innerHeight * .3 + 1,
            us.top >= A.bottom - 1 && Math.abs(sb.top - us.bottom) < 1,
            !!e && e.id == 'help']})()""")
        snap("4f-approve-float-%d" % n)
        if a != ["fixed", True, True, True, True, True]:
            fail("#844 approve bar with %d run(s): %r" % (n, a))
        # real taps while scrolled with the bar up: usage opens, search takes focus
        ex0 = page.get_attribute("#usage", "aria-expanded")
        page.click("#usage", timeout=5000)
        page.click("#sq", timeout=5000)
        if page.evaluate("document.activeElement.id") != "sq":
            fail("#844 search box not focused by a tap with %d run(s)" % n)
        if page.get_attribute("#usage", "aria-expanded") == ex0:
            fail("#844 usage tap did not toggle the status row with %d run(s)" % n)
        page.click("#usage", timeout=5000)  # back to the saved state
        page.unroute("**/api/approvals")
    page.route("**/api/approvals", lambda r: r.fulfill(json=[]))
    page.goto(base + "/"); page.wait_for_selector("#list li"); page.wait_for_timeout(400)
    if page.evaluate("document.querySelector('#approve').offsetHeight") != 0 or \
       page.evaluate("document.body.classList.contains('hasap')"):
        fail("#844 empty approve bar must take no space")
    page.unroute("**/api/approvals")  # later scenes: the real endpoint
    page.evaluate("scrollTo(0,0)")
    # #86: x in a gray circle clears the search box.
    page.fill("#sq", "zz")
    page.wait_for_selector("#sclr:not([hidden])"); snap("8-search-x")
    page.click("#sclr")
    if page.input_value("#sq") != "" or not page.is_hidden("#sclr"):
        fail("search x did not clear the box")
    # #216: popup view (conv off): Claude's comments get the same
    # background as the receptionist's chat bubbles (#137).
    page.evaluate("localStorage.setItem('conv','0')"); page.reload()
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments .c.claude")
    bg = page.evaluate("getComputedStyle(document.querySelector("
                       "'#comments .c.claude')).backgroundColor")
    if bg != chat_bg or (mode == "dark" and bg != "rgb(46, 53, 64)"):
        fail("#216 popup claude comment %r, chat bubble %r" % (bg, chat_bg))
    snap("8b-popup-claude-color"); page.click("#close")
    # #88: conversation view: top button is "<", Back button under
    # the chat closes the thread.
    page.evaluate("localStorage.setItem('conv','1')"); page.reload()
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments >> text=c5")
    if page.inner_text("#close") != "<":
        fail("conv view: top button is not <")
    page.evaluate("scrollTo(0,0)"); snap("9-conv")
    # #208 (item 719): in conv view the title bar sits on top of the
    # issue page and the sheet starts below it.
    top = page.evaluate("()=>{var r=document.getElementById('home')"
                        ".getBoundingClientRect(),e=document.elementFromPoint("
                        "r.left+r.width/2,r.top+r.height/2);return [e&&e.id,"
                        "document.getElementById('box').getBoundingClientRect()"
                        ".top-document.querySelector('h1')"
                        ".getBoundingClientRect().bottom]}")
    if top[0] != "home" or abs(top[1]) > 2:
        fail("#208 conv: title not on top of the issue: %r" % top)
    page.click("#back")
    if not page.is_hidden("#modal"):
        fail("Back button did not close the thread")
    # #103: after Send both back buttons must still be on screen.
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments >> text=c5")
    # #179: the reply box grows with the text, up to 30% of the screen.
    hh = "document.querySelector('#text').offsetHeight"
    h0 = page.evaluate(hh)
    page.fill("#text", "line\n" * 30)
    h1 = page.evaluate(hh)
    if not h0 < h1 <= PHONE_H * .3 + 3:
        fail(f"reply box did not grow to the cap: {h0} -> {h1}")
    snap("10a-tall-reply")
    # #280: even with a tall reply the comments keep room.
    ch = page.evaluate("document.querySelector('#box').getBoundingClientRect().height - document.querySelector('#head').offsetHeight - document.querySelector('#foot').offsetHeight")
    if ch < PHONE_H * .2:
        fail(f"comments area too small with a tall reply: {ch}px")
    page.fill("#text", "")
    if page.evaluate(hh) > h0 + 2:
        fail("reply box did not shrink when cleared")
    # #248: a send stays pending until the issue data lists it; fake
    # gh never does, so this route plays GitHub listing new comments.
    # #378: route_issue fetches the data once, before the route.
    def lists(body, ask=None):
        def edit(d):
            d["comments"].append({"who": "user", "author": "user1",
                "at": "2026-01-03T00:00:00Z", "body": body, "id": 999,
                "re": {}, "url": ""})
            d["total"] += 1
            if ask is not None:
                d["ask"] = ask
        return route_issue(page, base, 2, edit)
    shown = lists("a test reply")
    page.fill("#text", "a test reply"); page.click("#send")
    page.wait_for_timeout(1500); snap("10-conv-sent")
    page.unroute("**/api/issue/2*", shown)
    for b in ("#close", "#back"):
        r = page.evaluate("(s=>{const r=document.querySelector(s).getBoundingClientRect();"
                          "return [r.top,r.bottom,r.height]})('%s')" % b)
        if r[2] == 0 or r[0] < 0 or r[1] > PHONE_H:
            print("NOTE #103: %s not on screen after Send: %r" % (b, r))
    page.click("#back")
    # #101: an ask button hides the buttons and shows the answer at
    # once, before the post returns (read right after the tap).
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#ask button.yes")
    # #236: answer buttons are green / leaf brown / bark brown
    snap("10-ask-colors")
    want = {"yes": "rgb(46, 94, 52)", "mid": "rgb(122, 85, 53)",
            "no": "rgb(92, 64, 51)"}
    got = page.evaluate("""(()=>{const o={};for(const k of ['yes','mid','no']){
        const b=document.querySelector('#ask button.'+k);
        if(b)o[k]=getComputedStyle(b).backgroundColor}return o})()""")
    for k, v in got.items():
        if v != want[k]:
            fail("#236 %s button is %s, want %s (%s)" % (k, v, want[k], mode))
    for k in ("yes", "mid"):  # "no" is hidden by design (X skips)
        if k not in got:
            fail("#236 no %s button to check (%s)" % (k, mode))
    # #248: tap -> buttons gone, bubble shown, until the comment is
    # in the issue data; a failed post brings the buttons back.
    TAP = """(()=>{document.querySelector('#ask button.yes').click();
        return [document.querySelectorAll('#ask button').length,
                document.querySelectorAll('#comments .pend').length]})()"""
    ST = """[document.querySelectorAll('#ask button').length,
        document.querySelectorAll('#comments .pend').length]"""
    ans = page.text_content("#ask button.yes")
    held = []
    page.route("**/api/reply", lambda r: held.append(r))
    r = page.evaluate(TAP)
    if r != [0, 1]:
        fail("#101 ask tap not instant: %r" % r)
    for _ in range(50):
        if held:
            break
        page.wait_for_timeout(100)
    if not held:
        fail("#248 reply request not sent")
    else:
        held[0].fulfill(status=500, json={"error": "boom"})
    page.wait_for_selector("#msg:has-text('failed (500)')")
    page.wait_for_selector("#ask button.yes")
    r = page.evaluate(ST)
    if r[0] == 0 or r[1] != 0:
        fail("#248 failed post: buttons not back or bubble kept: %r" % r)
    page.unroute("**/api/reply")
    page.fill("#text", "")  # the failed answer was kept in the box
    # good post, but GitHub does not list the comment yet (fake gh
    # never does): the reload after 800 ms must not bring buttons back
    with page.expect_response("**/api/reply"):
        r = page.evaluate(TAP)
    page.wait_for_timeout(1500)
    r = page.evaluate(ST)
    if r != [0, 1]:
        fail("#248 buttons back before the comment shows: %r" % r)
    snap("10b-ask-pending")
    # now the issue data holds the answer: bubble -> real comment
    landed = lists(ans, [])
    try:
        page.locator("#comments .pend").wait_for(state="detached",
                                                 timeout=9000)
    except Exception:
        fail("#248 bubble not replaced by the real comment")
    r = page.evaluate("[...document.querySelectorAll('#comments .c')]"
                      ".slice(-1).map(c=>c.className+'|'+c.textContent)")
    if not r or "pend" in r[0] or ans not in r[0]:
        fail("#248 last message is not the real answer: %r" % r)
    page.unroute("**/api/issue/2*", landed)
    page.click("#back")
    # #120: a big noisy picture (no PNG fits) must be scaled to JPEG
    # under 1 MB, previewed, and sent to api/picture.
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments >> text=c5")
    # #120 v2: up to 5 per message; 2 picked at once, 3rd removed.
    page.set_input_files("#picf", [noise_png(), noise_png(40, "s.png")])
    t0 = time.time()
    try:
        # locator waits run no page eval (CSP blocks wait_for_function)
        page.locator("#picprev .pv").nth(1).wait_for(timeout=60000)
    except Exception as e:  # e: why the wait ended (CI-only failure)
        fail("#120 no preview after %.0f s; msg=%r; "
                         "page errors: %r; wait: %s" % (time.time() - t0,
                         page.text_content("#msg"), errors, str(e)[:400]))
    print("#120 picture scaled in %.1f s" % (time.time() - t0))
    # PICS is private to the app; the preview srcs are the same data.
    r = page.evaluate("[...document.querySelectorAll('#picprev img')]"
                      ".map(i=>[i.src.slice(0,15),i.src.length*.75])")
    if sorted(x[0] for x in r) != ["data:image/jpeg", "data:image/png;"] \
            or max(x[1] for x in r) > 950000:
        fail("#120 pictures not scaled: %r" % r)
    page.set_input_files("#picf", noise_png(30, "t.png"))
    page.locator("#picprev .pv").nth(2).wait_for()
    page.click("#picprev .pv:nth-child(3) button")
    if page.locator("#picprev .pv").count() != 2:
        fail("#120 x did not remove one picture")
    w = page.evaluate("['pic','send'].map(i=>document.getElementById(i)"
                      ".getBoundingClientRect().width)")
    if not w[1] > 2 * w[0]:
        fail("#120 send not wider than the icon: %r" % w)
    snap("11-picture")
    with page.expect_response("**/api/picture") as resp:
        page.fill("#text", "see this"); page.click("#send")
    if resp.value.status != 200:
        fail("#120 api/picture: %d" % resp.value.status)
    if len(json.loads(resp.value.request.post_data)["pngs"]) != 2:
        fail("#120 not 2 pictures sent")
    page.wait_for_timeout(300)
    if page.locator("#picprev .pv").count() or not page.is_hidden("#picprev"):
        fail("#120 picture kept after a good send")
    page.wait_for_timeout(1200); page.click("#back")
    # #131: user flows. After a reply or an edit the box must be
    # empty and no draft left (an edit draft used to come back).
    def box_clear(what):
        page.wait_for_timeout(1500)
        r = page.evaluate("[document.getElementById('text').value,"
                          "localStorage.getItem('draft2'),"
                          "document.getElementById('send').textContent]")
        if r[0] or r[1] or r[2] != "Send":
            fail("#131 %s left text: %r" % (what, r))
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments >> text=c5")
    page.click(".c:has-text('mine') .more")
    page.click(".menu button:has-text('Reply')")
    page.type("#text", "my reply")
    with page.expect_response("**/api/reply"):
        page.click("#send")
    box_clear("reply")
    page.click(".c:has-text('mine') .more")
    page.click(".menu button:has-text('Edit')")
    page.fill("#text", "mine, edited")
    with page.expect_response("**/api/edit") as er:
        page.click("#send")
    if er.value.status != 200:
        fail("#131 api/edit: %d" % er.value.status)
    box_clear("edit")
    # #126: a redraw of the open issue while typing keeps the text
    # and the draft. A reaction redraws via the same open_() path
    # as the 5 s live update (app code is private, not callable).
    page.type("#text", "half typed")
    # Old code skipped the poll while the box had focus.
    with page.expect_response("**/api/issue/2*", timeout=7000):
        page.focus("#text")
    with page.expect_response("**/api/issue/2*"):
        page.click(".c:has-text('mine') .re button >> nth=0")
    page.wait_for_timeout(500)
    r = page.evaluate("[document.getElementById('text').value,"
                      "localStorage.getItem('draft2')]")
    if r != ["half typed", "half typed"]:
        fail("#126 redraw lost typing: %r" % (r,))
    page.fill("#text", "")
    page.evaluate("localStorage.removeItem('draft2')")
    page.click("#back")
    G = "document.getElementById"
    # #124: scrolling to the top loads earlier messages and keeps
    # the reader's place. Tall messages so the box can scroll.
    # CSSOM rule on the app's own sheet: CSP blocks inline <style>.
    page.evaluate("document.styleSheets[0].insertRule("
                  "'#comments .c{min-height:300px}',0)")
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments >> text=c5")
    n0 = page.locator("#comments .c").count()
    # #226 CI flake: say WHY the button is missing, not a 30 s timeout.
    try:
        page.wait_for_selector("#comments .earlier", timeout=5000)
    except Exception:
        st = page.evaluate("[SHOW,MORE,LOADING,"
                           "document.getElementById('title')"
                           ".textContent,document.getElementById"
                           "('scr').scrollTop]")
        fail("#124 no earlier button: n=%d SHOW,MORE,LOADING,"
             "title,top=%r" % (n0, st))
        raise
    lbl = page.inner_text("#comments .earlier")
    # Place = distance from the bottom AT the top (what earlier()
    # saves). Same JS call: the scroll event fires a frame later.
    d0 = page.evaluate(f"(B=>{{B.scrollTop=0;return B.scrollHeight}})"
                       f"({G}('scr'))")
    page.wait_for_selector("#comments >> text=c0")
    page.wait_for_timeout(300)
    n1 = page.locator("#comments .c").count()
    d1 = page.evaluate(f"(B=>B.scrollHeight-B.scrollTop)({G}('scr'))")
    left = page.locator("#comments .earlier").count()
    if n1 <= n0 or left or abs(d1 - d0) > 2 or "more)" not in lbl:
        fail("#124 load earlier: %r" % [lbl, n0, n1, d0, d1, left])
    page.evaluate("document.styleSheets[0].deleteRule(0)")
    page.click("#back")
    # #122: a reaction must not jump the thread to the bottom.
    # #comments is made tall so the box scrolls; read near the top
    # (not at 0: that loads earlier messages, #124).
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments >> text=c5")
    page.evaluate(f"{G}('comments').style.minHeight='3000px';"
                  f"{G}('scr').scrollTop=50")
    # Debug log for a failure: every scroll position + fetch.
    page.evaluate(f"window.LG=[];{G}('scr').addEventListener('scroll',"
                  f"function(){{LG.push(this.scrollTop)}});"
                  "var F=window.fetch;window.fetch=function(u,o)"
                  "{LG.push(String(u));if(/react/.test(u))"
                  f"window.ST={G}('scr').scrollTop;"
                  "return F(u,o)}")
    # Fake c0-c5 have no id (react -> 400); "mine" has id 778.
    with page.expect_response("**/api/react") as rr:
        page.click(".c:has-text('mine') .re button >> nth=0")
    if rr.value.status != 200:
        fail("#122 api/react: %d" % rr.value.status)
    page.wait_for_timeout(1500)  # reload of the thread
    page.wait_for_timeout(300)
    # The click scrolls the button into view first, so compare
    # with scrollTop at the moment of the react call (window.ST).
    r = page.evaluate(f"[{G}('scr').scrollTop,{G}('scr').scrollHeight,"
                      f"window.ST,{G}('scr').clientHeight]")
    if r[2] is None or abs(r[0] - r[2]) > 2 or r[1] < 3000 \
            or r[0] >= r[1] - r[3] - 2:
        fail("#122 reaction moved the thread: %r %r"
                         % (r, page.evaluate("window.LG")))
    page.evaluate(f"{G}('comments').style.minHeight=''")
    # #184: the count shows at once and is undone if the post
    # fails. Fake c5 has no id (react -> 400); react fetches
    # are slowed so the in-between state can be read. Not c0:
    # only the newest 5 show (SHOW=5) and c0 is there only if
    # a scroll to the top loaded earlier ones (a race, #276).
    page.evaluate("window.F2=window.fetch;window.fetch=function(u,o)"
                  "{return /react/.test(u)?new Promise(function(k)"
                  "{setTimeout(k,800)}).then(function(){return F2(u,o)})"
                  ":F2(u,o)}")
    b = ".c:has-text('c5') .re button >> nth=0"
    t0 = page.inner_text(b)
    page.click(b)
    t1 = page.inner_text(b)
    page.wait_for_selector("#msg >> text=/^failed/")
    t2 = page.inner_text(b)
    page.evaluate("window.fetch=window.F2")

    def cnt(t):
        return int((t.split() + ["0"])[1])
    if cnt(t1) != cnt(t0) + 1 or t2 != t0:
        fail("#184 instant reaction: %r" % [t0, t1, t2])
    page.click("#back")
    page.evaluate("localStorage.removeItem('conv')")
    # #125: a picture link in a comment shows as a thumbnail.
    # Fake #10 links images/pic-1.png (a real 80x60 PNG). #10 is
    # not in the fake list (server tests count it): add a row to
    # api/list for this step only. App JS is private (an IIFE),
    # so open it by a click, not open_().
    def add_pic(route):
        r = route.fetch()
        d = r.json()
        row = dict(d[0], n=10, title="picture",
                   status="Queued")  # d[0] is Now (#186)
        route.fulfill(response=r, json=d + [row])
    page.route("**/api/list*", add_pic)
    page.goto(base + "/")
    page.click("#list li:not(.grp):has-text('picture')")
    page.unroute("**/api/list*")
    page.wait_for_selector("#comments img.thumb")
    for _ in range(50):
        if page.evaluate("document.querySelector("
                         "'#comments img.thumb').naturalWidth") > 0:
            break
        page.wait_for_timeout(100)
    else:
        fail("#125 thumbnail did not load")
    snap("12-thumbnail")
    # #201: big view, pinch zoom (fake 2 fingers), tap = reset,
    # tap at 1x = close.
    page.click("#comments img.thumb")
    page.wait_for_selector("#bigpic img")
    tf = page.evaluate("""() => {
      const v = document.getElementById('bigpic');
      const ev = (t, id, x) => v.dispatchEvent(new PointerEvent(t,
        {pointerId: id, clientX: x, clientY: 300, bubbles: true}));
      ev('pointerdown', 1, 100); ev('pointerdown', 2, 200);
      ev('pointermove', 2, 300); ev('pointerup', 2, 300);
      ev('pointerup', 1, 100);
      return v.querySelector('img').style.transform}""")
    if "scale(2)" not in tf:
        fail("#201 pinch did not zoom: %r" % tf)
    snap("12b-bigpic-zoom")
    page.click("#bigpic img")
    tf = page.eval_on_selector("#bigpic img", "e => e.style.transform")
    if "scale(1)" not in tf:
        fail("#201 tap did not reset zoom: %r" % tf)
    page.click("#bigpic img")
    if page.query_selector("#bigpic"):
        fail("#201 tap at 1x did not close")
    # #201 v2: swipe down 200 px closes, 50 px snaps back;
    # pinch to 0.5x closes.
    gest = """(g) => {
      const v = document.getElementById('bigpic');
      const ev = (t, id, x, y) => v.dispatchEvent(new PointerEvent(t,
        {pointerId: id, clientX: x, clientY: y, bubbles: true}));
      if (g == 'pinch') {
        ev('pointerdown', 1, 100, 300); ev('pointerdown', 2, 200, 300);
        ev('pointermove', 2, 150, 300); ev('pointerup', 2, 150, 300);
        ev('pointerup', 1, 100, 300);
      } else {
        ev('pointerdown', 1, 150, 200); ev('pointermove', 1, 150, 200 + g);
        ev('pointerup', 1, 150, 200 + g);
      }
      return !!document.getElementById('bigpic')}"""
    for g, want in ((50, True), (200, False), ("pinch", False)):
        if not page.query_selector("#bigpic"):
            page.click("#comments img.thumb")
            page.wait_for_selector("#bigpic img")
        if page.evaluate(gest, g) != want:
            fail("#201 gesture %r: open=%r" % (g, not want))
    # #252: a GitHub .md link opens the md reader popup. The fake
    # file has a <script>, an <img onerror> and a javascript: link:
    # all must stay text / no link. A relative link opens in place.
    page.click("#comments a:has-text('wiki/a.md')")
    page.wait_for_selector("#mdview .mdbody h2")
    md = page.evaluate("""() => {
      const b = document.querySelector('#mdview .mdbody'),
            a = t => [...b.querySelectorAll('a')].find(x => x.textContent == t);
      return {h: b.querySelector('h2').textContent,
              bad: b.querySelectorAll('script,img').length,
              pre: b.querySelector('pre').textContent,
              js: a('bad') && a('bad').hasAttribute('href'),
              next: a('next page') && a('next page').href,
              bold: (b.querySelector('b') || {}).textContent,
              bullet: getComputedStyle(b.querySelector('li')).display,
              x: document.querySelector('#mdview .mdhead button')
                   .getBoundingClientRect().height}}""")
    want = {"h": "Title A", "bad": 0, "pre": "<script>x</script>", "js": False,
            "next": "https://github.com/o/docs/blob/main/wiki/b.md", "bold": "bold",
            "bullet": "list-item"}
    if {k: md[k] for k in want} != want or md["x"] < 44:
        fail("#252 md reader: %r" % md)
    snap("12c-md-reader")
    page.click("#mdview a:has-text('next page')")
    page.wait_for_selector("#mdview .mdbody h3:has-text('Page B')")
    if page.locator("#mdview").count() != 1:
        fail("#252 relative link: not one reader")
    page.click("#mdview .mdhead button")
    if page.query_selector("#mdview"):
        fail("#252 x did not close the reader")
    page.click("#back")
    # #142: "?" help button: chat panel + feedback form.
    def api_new(ok):
        def f(route):
            if ok:
                route.fulfill(json={"n": 99})
            else:
                route.fulfill(status=500, json={"error": "boom"})
        page.unroute("**/api/new")
        page.route("**/api/new", f)

    def fill_create():
        page.fill("#ntitle", "help test")
        page.click("#ncreate")
    page.click("#help"); snap("13-help-menu")
    api_new(True)
    # #150: a picked priority must not stick to the next new issue.
    page.click("#hfeed"); page.select_option("#nprio", "P1")
    # #143: a feedback picture: thumbnail, sent, cleared after.
    # Upload is faked: CI has no GitHub login.
    page.route("**/api/upload", lambda r: r.fulfill(
        json={"name": "f143.png"}))
    page.set_input_files("#npicf", noise_png(40, "f.png"))
    page.locator("#npics .pv").first.wait_for(timeout=60000)
    snap("14-feedback-picture")
    with page.expect_request("**/api/new") as rq:
        fill_create()
    if json.loads(rq.value.post_data).get("pics") != ["f143.png"]:
        fail("#143 picture not sent")
    # #212: feedback carries the page it came from.
    bd = json.loads(rq.value.post_data).get("body", "")
    if "From page: " not in bd or "<details>" not in bd:
        fail("#212 page not attached: %r" % bd[:80])
    page.wait_for_selector("#sent", state="visible")
    snap("14-help-sent")
    if page.locator("#npics .pv").count():
        fail("#143 picture kept after create")
    if page.is_visible("#newmodal"):
        fail("#142 form still open after ? create")
    page.wait_for_selector("#sent", state="hidden", timeout=2500)
    api_new(False)
    page.click("#help"); page.click("#hfeed")
    if page.input_value("#nprio") != "Auto":  # #500: reset goes to Auto
        fail("#150 priority kept after create")
    # #212: no paste box; page checkbox left of its text, one line.
    if page.locator("#npaste").count():
        fail("#212 paste box still there")
    if not page.is_visible("#npagel"):
        fail("#212 page box missing on the ? form")
    else:
        ib = page.locator("#npage").bounding_box()
        tb = page.locator("#npagel > span").bounding_box()
        if ib["x"] + ib["width"] > tb["x"] or abs(
                (ib["y"] + ib["height"] / 2)
                - (tb["y"] + tb["height"] / 2)) > 3:
            fail(f"#212 checkbox not left of text: {ib} {tb}")
        snap("17-feedback-page-box")
    fill_create()
    page.wait_for_selector("#nmsg >> text=failed: boom")
    if not page.is_visible("#newmodal"):
        fail("#142 form closed on error")
    page.click("#newclose")
    api_new(True)
    page.click("#new")
    if page.is_visible("#npagel"):
        fail("#212 page box shown on + form")
    with page.expect_request("**/api/new") as rq:
        fill_create()
    if "From page" in json.loads(rq.value.post_data)["body"]:
        fail("#212 page attached on + form")
    page.wait_for_selector("#nmsg >> text=created #99")
    if not page.is_visible("#newmodal"):
        fail("#142 + form closed after create")
    page.click("#newclose"); page.unroute("**/api/new")
    # #959: a create that times out says "could not reach" when no ping got
    # through while it waited, else "slow"; one retry with the same cid.
    def timeout_case(pings_ok, want):
        seen = []
        sent = []  # a working ping flushes the kept failure to the log
        on_req = lambda r: sent.append(r.post_data) if (
            r.method == "POST" and "api/client-error" in r.url
            and "fetch-fail" in (r.post_data or "")) else None
        page.on("request", on_req)
        page.evaluate("window.NEW_TIMEOUT_MS=1200")
        page.evaluate("""ok=>{window.POK=0;window.PTRY=0;window.__pi=setInterval(
            ()=>{window.PTRY=Date.now();if(ok)window.POK=Date.now()},150)}""", pings_ok)
        page.route("**/api/new", lambda r: seen.append(
            json.loads(r.request.post_data)["cid"]))  # never answered
        if not pings_ok:  # the page's own live pings must not get through
            page.route("**/api/active", lambda r: r.abort())
        page.click("#new"); fill_create()
        try:
            page.wait_for_selector("#nmsg >> text=" + want, timeout=15000)
        except Exception:
            fail("#959 no %r after a timeout (pings_ok=%s): %r" % (
                want, pings_ok, page.inner_text("#nmsg")))
        page.evaluate("clearInterval(window.__pi)")
        page.unroute("**/api/new")
        if not pings_ok:
            page.unroute("**/api/active")
        if len(seen) != 2 or seen[0] != seen[1]:
            fail("#959 retry did not reuse the id: %r" % seen)
        page.wait_for_timeout(300)
        page.remove_listener("request", on_req)
        if not sent and not page.evaluate("JSON.parse(localStorage.getItem('fetchfail')||'[]').length"):
            fail("#959 the failure was not kept for the log")
        page.evaluate("localStorage.removeItem('fetchfail')")
        page.click("#newclose")
    timeout_case(False, "could not reach the server")
    timeout_case(True, "timed out: the server is slow")
    page.click("#help"); page.click("#hchat")
    page.wait_for_selector("#chatframe")
    page.frame_locator("#chatframe").locator("#chatlog").wait_for(state="attached")
    snap("15-help-chat")
    page.click("#cpmin")
    page.wait_for_selector("#chattab", state="visible")
    page.click("#chattab")
    if page.locator("#chatframe").count() != 1 \
            or not page.is_visible("#chatpanel"):
        fail("#142 chat panel not restored")
    # #142: "?" over the chat panel: menu on top, feedback
    # minimizes the chat so the form is not hidden under it.
    page.click("#help"); page.click("#hfeed")
    if page.is_visible("#chatpanel"):
        fail("#142 chat panel covers the form")
    page.click("#newclose"); page.click("#chattab"); page.click("#cpmin")
    # #142: "?" must be tappable over full-screen sheets.
    # click() fails if another element covers it.
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#modal", state="visible")
    page.click("#help", timeout=5000); snap("16-help-on-issue")
    page.click("#hfeed"); page.click("#newclose")
    page.click("#help"); page.click("#hchat")
    page.wait_for_selector("#chatpanel", state="visible")
    page.click("#cpmin")
    hq_align("issue")
    # #215: the title row (and its chat button) stays above the issue
    # page; the button opens the chat and a second tap minimizes it.
    page.click("#chattab", timeout=5000)
    page.wait_for_selector("#chatpanel", state="visible")
    page.click("#chattab", timeout=5000)
    page.wait_for_selector("#chatpanel", state="hidden")
    page.click("#close")
    # #215 v3: the chat window has no x; the Settings box hides the
    # chat button (kept after reload), "Open chat" still works.
    page.click("#chattab")
    if page.locator("#cpx").count():
        fail("#215 chat window still has an x")
    snap("18a-chat-window-no-x")
    page.click("#cpmin")
    page.click("#help"); page.click("#hset")
    page.uncheck("#chatbtn"); snap("18b-setting-chat-button-off")
    page.click("#setclose")
    page.wait_for_selector("#chattab", state="hidden")
    page.reload(); page.wait_for_selector("#list li")
    if page.is_visible("#chattab"):
        fail("#215 chat button back after reload despite the setting")
    snap("18-chat-button-hidden")
    page.click("#help"); page.click("#hchat")
    page.wait_for_selector("#chatpanel", state="visible")
    page.click("#cpmin")
    page.click("#help"); page.click("#hset"); page.check("#chatbtn")
    page.click("#setclose")
    if not page.is_visible("#chattab"):
        fail("#215 setting did not bring the button back")
    page.click("#help"); page.click("#hset")
    no_help_over("Settings")  # #972
    page.click("#setclose")
    for p in ("chat", "sketch", "stats", "schedule", "activity", "live"):
        page.goto(base + "/" + p)
        page.click("#help", timeout=5000)
        page.wait_for_selector("#helpmenu", state="visible")
        # #241: Activity log + live view in the ? menu, not on
        # their own page
        for i, own in (("hact", "activity"), ("hlive", "live")):
            n = page.locator(f"#helpmenu #{i}:visible").count()
            if n != (0 if p == own else 1):
                fail(f"#241 #{i} on /{p}: {n}")
        if p == "schedule":
            snap("19b-help-menu-241")
            page.click("#hlive")
            page.wait_for_url("**/live", timeout=5000)
            page.go_back()
        # #215: chat button in the title row everywhere but on the chat page
        if page.locator("h1 #chattab").count() != (0 if p == "chat" else 1):
            fail(f"#215 chat button on /{p}: {page.locator('h1 #chattab').count()}")
        chat_by_help(p)
        if p == "stats":
            hq_align("stats"); snap("19-stats-title")
        if p == "stats":
            # #936: the Flow panel fills in from a background refresh;
            # at 375 px wide it must fit without sideways scroll
            page.set_viewport_size({"width": PHONE_W, "height": 700})
            for _ in range(20):
                page.goto(base + "/stats")
                if page.locator("#flow li").count():
                    break
                page.wait_for_timeout(500)
            ft = page.locator("#flow").inner_text() if page.locator("#flow").count() else ""
            if "Cycle, worker cards: median 2.0 h" not in ft or "Workers: busy" not in ft:
                fail("#936 Flow panel text: %r" % ft)
            if page.evaluate("document.documentElement.scrollWidth") > PHONE_W:
                fail("#936 /stats wider than the phone")
            fb = page.locator("#flow").bounding_box()
            if fb["x"] < 0 or fb["x"] + fb["width"] > PHONE_W:
                fail("#936 Flow panel off screen: %r" % fb)
            snap("19c-stats-flow-936")
            page.set_viewport_size({"width": PHONE_W, "height": PHONE_H})
    if mode == "light":
        sketch_picture()
    # #177 (827): an issue link in the activity log opens that
    # issue's sheet, not just the list. Earlier steps commented,
    # so the log has rows with issue numbers.
    page.goto(base + "/activity")
    a = page.locator("#atab a").first
    want = a.text_content()
    snap("20-activity")
    a.click()
    page.wait_for_selector("#modal", state="visible", timeout=5000)
    page.wait_for_selector(f"#title >> text=/^{want} /")
    snap("20b-activity-link-opens-issue")
    # #283: older rows load when the end is reached: the first page
    # is 50, scrolling adds rows, none twice, and it ends. take-
    # screenshots.sh seeded 130 lines (issue numbers 1000..1129).
    page.goto(base + "/activity")
    rows = lambda: page.locator("#atab tr").count() - 1
    if rows() != 50:
        fail(f"#283 first page has {rows()} rows, want 50")
    snap("20c-activity-first-page")
    # #1047: Alerts = newest comments of fixed issues
    page.goto(base + "/alerts")
    if page.locator("#alerts li").count() != 50:
        fail("#1047 /alerts does not list 50 comments")
    snap("1047-alerts")
    # #3239: Scores S1 at 390 px: four cards in order, no sideways scroll
    page.set_viewport_size({"width": 390, "height": 700})
    page.goto(base + "/scores")
    ids = page.eval_on_selector_all("#scores section", "e=>e.map(x=>x.id)")
    if ids != ["score-safety", "score-flow", "score-honesty", "score-cost"]:
        fail(f"#3239 scores cards {ids}")
    if page.evaluate("document.documentElement.scrollWidth>innerWidth"):
        fail("#3239 /scores scrolls sideways at 390 px")
    snap("3239-scores")
    page.set_viewport_size({"width": PHONE_W, "height": PHONE_H})
    # #5117: Open asks at 390 px: blocks, 44 px targets, no sideways scroll,
    # a tap removes its block, and the last one leaves the empty state
    page.set_viewport_size({"width": 390, "height": 700})
    open(os.environ["GH_NEW"] + "_threeasks", "w").close()  # cards 20, 21 ask too
    page.request.get(base + "/api/open-asks?fresh=1")  # reread the list now
    page.goto(base + "/open-asks")
    page.wait_for_selector(".oa", timeout=15000)
    n0 = page.locator(".oa").count()
    if n0 != 3:
        fail(f"#5117 /open-asks shows {n0} ask blocks, wanted 3")
    if page.evaluate("document.documentElement.scrollWidth>innerWidth"):
        fail("#5117 /open-asks scrolls sideways at 390 px")
    small = page.evaluate("[...document.querySelectorAll('.oa button,.oa a')].filter(e=>e.getBoundingClientRect().height<44).length")
    if small:
        fail(f"#5117 {small} targets under 44 px on /open-asks")
    snap("5117-open-asks")
    page.locator(".oaopt").first.click()
    for _ in range(50):  # locator polls only: CSP blocks wait_for_function
        if page.locator(".oa").count() < n0:
            break
        page.wait_for_timeout(100)
    else:
        fail("#5117 the block stays after a tap")
    snap("5117-open-asks-after-answer")
    while page.locator(".oaopt").count():
        k = page.locator(".oa").count()
        page.locator(".oaopt").first.click()
        for _ in range(50):
            if page.locator(".oa").count() < k:
                break
            page.wait_for_timeout(100)
        else:
            fail("#5117 the block stays after a tap")
            break
    if "Nothing needs you" not in page.inner_text("#oastat"):
        fail("#5117 no empty state after the last answer")
    snap("5117-open-asks-empty")
    os.remove(os.environ["GH_NEW"] + "_threeasks")
    page.set_viewport_size({"width": PHONE_W, "height": PHONE_H})
    # #1011: plain words, and both tables fit 375 px with no sideways
    # scroll; the address column is hidden on a phone
    page.set_viewport_size({"width": PHONE_W, "height": 700})
    for path, tab in (("activity", "#atab"), ("stats", "#stab")):
        page.goto(base + "/" + path)
        if page.evaluate("document.documentElement.scrollWidth") > PHONE_W:
            fail(f"#1011 /{path} wider than the phone")
        tb = page.locator(tab).bounding_box()
        if tb["x"] < 0 or tb["x"] + tb["width"] > PHONE_W:
            fail(f"#1011 {tab} off screen: {tb!r}")
        txt = page.locator(tab).inner_text()
        for bad in ("feedread", "unreact", "gsu", "acts"):
            if bad in txt.split("\n")[0] or (path == "activity" and bad in txt):
                fail(f"#1011 jargon {bad!r} in {tab}")
    if page.locator("#atab th.ip:visible, #atab td.ip:visible").count():
        fail("#1011 address column visible at 375 px")
    snap("20b-activity-375-1011")
    page.set_viewport_size({"width": PHONE_W, "height": PHONE_H})
    page.goto(base + "/activity")
    # one scroll to the end loads one page; scroll again until the end
    # (no wait_for_function: CSP0 forbids it)
    page.locator("#aend").scroll_into_view_if_needed()
    page.wait_for_selector("#atab tr >> nth=51", state="attached")
    snap("20c2-activity-more-rows")
    for _ in range(20):
        if page.inner_text("#aend") == "End of log":
            break
        page.locator("#aend").scroll_into_view_if_needed()
        page.wait_for_timeout(400)
    snap("20d-activity-end-of-log")
    total = page.evaluate("""async()=>{let n=0,b=null;for(;;){
      let d=await (await fetch('api/activity'+(b===null?'':'?before='+b))).json();
      n+=d.rows.length;if(d.next===null)return n;b=d.next}}""")
    if rows() != total or total < 130:
        fail(f"#283 table has {rows()} rows, server has {total}")
    seen = page.eval_on_selector_all("#atab a", "e=>e.map(a=>a.textContent)")
    big = [x for x in seen if x.startswith("#1") and len(x) == 5 and int(x[1:]) >= 1000]
    if len(big) != 130 or len(set(big)) != 130:
        fail(f"#283 seeded rows: {len(big)} shown, {len(set(big))} distinct, want 130")
    if page.inner_text("#aend") != "End of log":
        fail("#283 no end-of-log line")
    if page.evaluate("document.documentElement.scrollWidth") > PHONE_W:
        fail("#283 activity page wider than the phone")

def snap_page(page, name):
    page.wait_for_timeout(400)
    page.screenshot(path=os.path.join(out, f"{name}.png"))

def until(page, js, tries=100):
    """Poll a JS expression until true (wait_for_function is banned:
    the page CSP blocks its eval, CSP0)."""
    for _ in range(tries):
        if page.evaluate(js):
            return
        page.wait_for_timeout(100)
    raise Exception("timeout waiting for: " + js[:80])

def search_hides_sched(browser):
    """#908: while the search box has text the Scheduled tasks box is
    hidden; clearing (empty text or the x button) shows it again."""
    for mode in ("light", "dark"):
        ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                                  color_scheme=mode, locale="en-US")
        ctx.add_init_script(f"localStorage.setItem('mode','{mode}')")
        page = ctx.new_page()
        page.on("pageerror", lambda e, m=mode: errors.append(f"908 {m}: {e}"))
        page.goto(base + "/")
        page.wait_for_selector("#list li")
        if not page.is_visible("#schedsec"):
            fail(f"#908 ({mode}): schedsec not visible before search")
        page.fill("#sq", "zebra")
        if page.is_visible("#schedsec"):
            fail(f"#908 ({mode}): schedsec still visible while searching")
        page.fill("#sq", "")
        if not page.is_visible("#schedsec"):
            fail(f"#908 ({mode}): schedsec not back after empty text")
        page.fill("#sq", "zebra")
        page.click("#sclr")
        if not page.is_visible("#schedsec"):
            fail(f"#908 ({mode}): schedsec not back after x button")
        ctx.close()


def sched_box_scroll(browser):
    """#1119: with 20 runs the Scheduled tasks box lists the oldest run
    first, shows exactly 8 rows and scrolls the rest inside the box,
    starts at the newest run (also when it was folded and opens later),
    keeps the user's place after a refresh when they scrolled up, and the
    frequent-jobs line sits below the scroll area. Light starts folded
    (tap #usage), dark starts open. api/sched-runs is faked here so the
    shared sample data stays as it is."""
    runs = [{"job": "job%02d" % k, "at": 1768226400 - 600 * k, "ok": k != 3}
            for k in range(20)]  # newest first, like the API
    reply = json.dumps({"runs": runs, "frequent": 2, "failed": 0,
                        "last": 1768226400})
    js = """(()=>{var u=document.querySelector('#schedl'),f=document.querySelector('#schedf'),
      li=[...u.children],r=u.getBoundingClientRect(),h=li[0].getBoundingClientRect().height;
      return {n:li.length,first:li[0].textContent.slice(0,5),last:li[li.length-1].textContent.slice(0,5),
      rows:Math.round(u.clientHeight/h),bottom:u.scrollHeight-u.scrollTop-u.clientHeight,
      top:u.scrollTop,fBelow:f.getBoundingClientRect().top>=r.bottom-1,fShown:f.offsetParent!==null}})()"""
    for mode in ("light", "dark"):
        ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                                  color_scheme=mode, locale="en-US")
        ctx.add_init_script(f"localStorage.setItem('mode','{mode}')"
                            + (";localStorage.setItem('sopen','1')" if mode == "dark" else ""))
        page = ctx.new_page()
        page.route("**/api/sched-runs", lambda r: r.fulfill(
            status=200, content_type="application/json", body=reply))
        page.on("pageerror", lambda e, m=mode: errors.append(f"1119 {m}: {e}"))
        page.goto(base + "/")
        page.wait_for_selector("#schedl li", state="attached")
        if not page.is_visible("#schedsec"):
            page.click("#usage")
        page.wait_for_selector("#schedsec", state="visible")
        page.wait_for_timeout(200)
        v = page.evaluate(js)
        if v["n"] != 20 or v["first"] != "job19" or v["last"] != "job00":
            fail(f"#1119 ({mode}): not oldest first: {v}")
        if v["rows"] != 8:
            fail(f"#1119 ({mode}): box shows {v['rows']} rows, not 8: {v}")
        if v["bottom"] > 2:
            fail(f"#1119 ({mode}): not scrolled to the newest run: {v}")
        if not (v["fShown"] and v["fBelow"]):
            fail(f"#1119 ({mode}): frequent line not below the list: {v}")
        page.screenshot(path=os.path.join(out, f"{mode}-1119-sched-box.png"))
        # #1187: a middle place, not 0: a rebuild alone also ends at 0.
        page.evaluate("document.querySelector('#schedl').scrollTop=40")
        page.wait_for_timeout(100)
        page.click("#refresh")  # load() -> usage() -> schedget(); app JS is in a closure
        page.wait_for_timeout(500)
        v = page.evaluate(js)
        if v["top"] != 40:
            fail(f"#1119 ({mode}): refresh moved the user's scroll place: {v}")
        ctx.close()


def sched_job_toggle(browser):
    """#2867: a report run row with jobs lists one line per job, open
    at load; one tap on its - button hides them (+, aria-expanded
    false), the other rows stay as they were. Screenshots: open and
    one row folded. api/sched-runs is faked."""
    jobs = [{"name": "usage", "result": "ok", "exit": 0},
            {"name": "weekly", "result": "failed", "exit": 2},
            {"name": "digest", "result": "running", "exit": None}]
    runs = [{"job": "report-runner", "label": "Report jobs", "ok": False,
             "at": 1768226400, "jobs": jobs},
            {"job": "report-runner", "label": "Report jobs", "ok": True,
             "at": 1768222800, "jobs": jobs[:1]},
            {"job": "backup", "at": 1768219200, "ok": True}]
    reply = json.dumps({"runs": runs, "frequent": 0, "failed": 0, "last": 0})
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                              locale="en-US")
    ctx.add_init_script("localStorage.setItem('sopen','1')")
    page = ctx.new_page()
    page.route("**/api/sched-runs", lambda r: r.fulfill(
        status=200, content_type="application/json", body=reply))
    page.on("pageerror", lambda e: errors.append(f"2867: {e}"))
    page.goto(base + "/")
    page.wait_for_selector("#schedl .sjt", state="attached")
    if not page.is_visible("#schedsec"):
        page.click("#usage")
    page.wait_for_selector("#schedsec", state="visible")
    js = """(()=>[...document.querySelectorAll('#schedl li')].map(li=>{
      var b=li.querySelector('.sjt'),w=li.querySelector('.sjl');
      return {b:b?b.textContent:null,x:b?b.getAttribute('aria-expanded'):null,
      h:b?Math.round(b.getBoundingClientRect().height):0,
      lines:w&&w.offsetParent?[...w.children].map(d=>d.textContent+(d.className=='bad'?'!':'')):[]}}))()"""
    v = page.evaluate(js)
    want = ["usage ok", "weekly failed (exit 2)!", "digest running"]
    if [r["b"] for r in v] != [None, "-", "-"] or v[2]["lines"] != want \
            or v[1]["lines"] != ["usage ok"] or v[2]["x"] != "true":
        fail(f"#2867: job lines not open at load: {v}")
    if v[2]["h"] < 44:
        fail(f"#2867: toggle under 44 px: {v}")
    page.screenshot(path=os.path.join(out, "light-2867-sched-jobs.png"))
    page.locator("#schedl li").nth(2).locator(".sjt").click()
    v = page.evaluate(js)
    if v[2]["b"] != "+" or v[2]["x"] != "false" or v[2]["lines"] \
            or v[1]["lines"] != ["usage ok"]:
        fail(f"#2867: one tap did not fold only that row: {v}")
    page.screenshot(path=os.path.join(out, "light-2867-sched-jobs-folded.png"))
    ctx.close()


def status_row(browser):
    """#956: less chrome above the first card at 390x844 (UX walk 1, 4, 13).
    Closed by default: the first card starts at y <= 300, the alarm stays
    on the status row (#251); a tap opens the server and Stop all lines.
    A jump to the status banner is not covered by the sticky bars.
    While the search box has text the status block is hidden (#908)."""
    ctx = browser.new_context(plain=True, viewport={"width": 390, "height": 844}, locale="en-US")
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"956: {e}"))
    page.goto(base + "/")
    page.wait_for_selector("#list li")
    page.wait_for_selector("#usage .uc")
    page.wait_for_timeout(1500)
    m = page.evaluate("""(()=>{var q=function(s){return document.querySelector(s)},
      L=q('#list li:not(.grp)'),N=q('#nowl li'),F=N&&N.offsetParent?N:L;
      return [F.getBoundingClientRect().top-q('#approve').offsetHeight,q('#sdet').offsetParent===null,
      q('#usage').getAttribute('aria-expanded'),q('#usage').textContent.length,
      !!q('#usage .uc'),q('#cstat').offsetParent===null,q('#schedsec').offsetParent===null]})()""")
    if m[0] > 300:
        fail("#956 first card top %.0f px, over 300: %r" % (m[0], m))
    # #1010: the wiki / sketch / chat links are 44 px tap targets, with #956 still green
    lk = page.evaluate("[...document.querySelectorAll('#links a')].map(a=>a.getBoundingClientRect().height)")
    if len(lk) != 4 or min(lk) < 44:  # #5117: asks link added
        fail("#1010 link row under the title not 44 px high: %r" % lk)
    if not m[1] or m[2] != "false":
        fail("#956 status details not folded by default: %r" % m)
    if not (m[5] and m[6]):
        fail("#956 status banner or Scheduled box not folded by default: %r" % m)
    if not m[4]:
        fail("#956 alarm chip missing on the status row: %r" % m)
    # #3509: a LOW-SUPPLY line (idle workers in a P0) shows "Alarm 1", not "Alarm OK"
    def lowsup(r):
        d = r.fetch().json()
        d["alarm"] = {"state": "alarm", "lines": ["LOW-SUPPLY: 0 startable cards for 3 free workers"
                                                  " (need free + 2) for 10 min; causes: p0-standby, pinned"]}
        r.fulfill(json=d)
    page.route("**/api/status*", lowsup)
    page.reload(); page.wait_for_selector("#usage .uc.bad")
    u = page.evaluate("[...document.querySelectorAll('#usage .uc')].map(e=>e.textContent)")
    if "Alarm 1" not in u or "Alarm OK" in u:
        fail("#3509 LOW-SUPPLY alarm not shown as Alarm 1 on the status row: %r" % u)
    page.unroute("**/api/status*", lowsup)
    page.reload(); page.wait_for_selector("#list li"); page.wait_for_selector("#usage .uc")
    page.wait_for_timeout(500)
    page.click("#usage")
    o = page.evaluate("[document.querySelector('#sdet').offsetParent!==null,document.querySelector('#usage').getAttribute('aria-expanded'),localStorage.getItem('sopen')]")
    if o != [True, "true", "1"]:
        fail("#956 tap does not open the status details: %r" % o)
    # #1157: opened while scrolled to the bottom: lines come into view; closing does not scroll
    page.click("#usage")
    page.evaluate("var z=document.createElement('div');z.id='pad1157';z.style.height='3000px';document.body.appendChild(z);scrollTo(0,document.documentElement.scrollHeight)")
    page.wait_for_timeout(200)
    y0 = page.evaluate("scrollY")
    page.click("#usage")
    page.wait_for_timeout(500)
    t = page.evaluate("[document.querySelector('#sdet').getBoundingClientRect().top,(function(){var b=document.querySelector('#sbar').getBoundingClientRect(),d=document.querySelector('#sdet').getBoundingClientRect();return b.top<=d.top?b.bottom:0})(),innerHeight,scrollY]")  # sbar only covers sdet when it sits above it (at scrollY 0 it is below)
    snap_page(page, "4g-alarm-scrolled-open")
    if not (t[3] < y0 and t[1] - 2 <= t[0] < t[2]):
        fail("#1157 status lines not in view after tap while scrolled down: %r y0=%r" % (t, y0))
    page.evaluate("scrollTo(0,document.documentElement.scrollHeight)")
    page.wait_for_timeout(200)
    y1 = page.evaluate("scrollY")
    page.click("#usage")
    page.wait_for_timeout(300)
    if page.evaluate("scrollY") < y1 - 1000:
        fail("#1157 closing the status row jumped the page")
    page.click("#usage")  # leave open, as the next check expects
    if page.evaluate("document.querySelector('#usage').getAttribute('aria-expanded')") != "true":
        fail("#1157 reopen failed")
    page.evaluate("document.getElementById('pad1157').remove()")
    # finding 4 (left open by the tap above): a jump to the banner leaves it below the sticky bars
    page.evaluate("document.querySelector('#cstat').scrollIntoView()")
    page.wait_for_timeout(400)
    c = page.evaluate("""[document.querySelector('#cstat').getBoundingClientRect().top,
      document.querySelector('#sbar').getBoundingClientRect().bottom]""")
    if c[0] < c[1] - 1:
        fail("#956 sticky bars cover the status banner: %r" % c)
    page.evaluate("scrollTo(0,0)")
    # #971: at rest (top of the page, no jump) the banner sits below the search bar, not under it
    page.wait_for_timeout(200)
    c = page.evaluate("""[document.querySelector('#cstat').getBoundingClientRect().top,
      document.querySelector('#sbar').getBoundingClientRect().bottom]""")
    if c[0] < c[1] - 1:
        fail("#971 search bar covers the status banner at the top of the page: %r" % c)
    if not page.is_visible("#schedsec"):
        fail("#956 Scheduled box not shown when the status row is open")
    # finding 13: search hides the status block, clearing brings it back
    page.fill("#sq", "zebra")
    v = page.evaluate("[document.querySelector('#cstat').offsetParent!==null,document.querySelector('#sdet').offsetParent!==null]")
    if v != [False, False]:
        fail("#956 status block still shown while searching: %r" % v)
    page.fill("#sq", "")
    if not page.is_visible("#cstat"):
        fail("#956 status banner not back after search is cleared")
    ctx.close()


def file_attach(browser):
    """#774: PDF and text files next to pictures, at phone width.
    Chat: chips with name, size and a 44 px x; a refused type says why;
    the request carries the file inline. New issue (the ? form): the
    file uploads on attach (faked: CI has no GitHub login), the chip
    shows, x asks the server to delete it, Create sends the name."""
    import json as J
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                              locale="en-US")
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"fileattach: {e}"))
    posts = []
    page.route("**/api/chat", lambda r: (posts.append(J.loads(r.request.post_data)),
                                        r.fulfill(json={"answer": "ok", "sid": "77477477-7477-4477-8477-774774774774", "routed": ""})))
    page.route("**/api/chat/updates/*", lambda r: r.fulfill(json={"events": []}))
    page.goto(base + "/chat")
    pdf = {"name": "a-very-long-report-name-for-the-phone.pdf", "mimeType": "application/pdf",
           "buffer": b"%PDF-1.4\n" + b"x" * 2048}
    txt = {"name": "notes.txt", "mimeType": "text/plain", "buffer": b"hello\n"}
    page.set_input_files("#cpicf", [pdf, txt])
    until(page, "document.querySelectorAll('#cpics .fchip').length==2")
    chips = page.evaluate("[...document.querySelectorAll('#cpics .fchip')].map(c=>[c.textContent,"
                          "c.getBoundingClientRect().right<=innerWidth,c.querySelector('.fx').getBoundingClientRect().width,"
                          "c.querySelector('.fx').getBoundingClientRect().height])")
    if "2 KB" not in chips[0][0] or "6 B" not in chips[1][0] or not all(c[1] for c in chips) \
            or any(c[2] < 44 or c[3] < 44 for c in chips):
        fail("#774 chat chips (text, inside screen, x >= 44 px): %r" % chips)
    page.set_input_files("#cpicf", {"name": "page.html", "mimeType": "text/html", "buffer": b"<b>x</b>"})
    until(page, "document.getElementById('msg').textContent.indexOf('PDF or text files only')>0")
    if page.locator("#cpics .fchip").count() != 2:
        fail("#774 a refused file made a chip")
    snap_page(page, "774-chat-file-chips")
    page.click("#cpics .fchip:nth-child(2) .fx")
    if page.locator("#cpics .fchip").count() != 1:
        fail("#774 x did not remove the chip")
    page.fill("#q", "read this")
    page.click("#qsend")
    until(page, "!document.getElementById('qsend').disabled")
    if not posts or [d["name"] for d in posts[0].get("docs", [])] != [pdf["name"]] or posts[0].get("pngs"):
        fail("#774 chat request: %r" % [list(x) for x in posts])
    if page.locator("#cpics .fchip").count():
        fail("#774 chip kept after send")
    ctx.close()
    # new issue form
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H}, locale="en-US")
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"fileattach2: {e}"))
    ups, dels, news = [], [], []
    page.route("**/api/upload", lambda r: (ups.append(J.loads(r.request.post_data)),
                                          r.fulfill(json={"name": "files/file-1-aaaaaa.pdf"})))
    page.route("**/api/unupload", lambda r: (dels.append(J.loads(r.request.post_data)), r.fulfill(json={"ok": True})))
    page.route("**/api/new", lambda r: (news.append(J.loads(r.request.post_data)), r.fulfill(json={"n": 99})))
    page.goto(base + "/")
    page.click("#help"); page.click("#hfeed")
    page.set_input_files("#npicf", pdf)
    page.locator("#npics .fchip").first.wait_for(timeout=10000)
    until(page, "!document.querySelector('#npics .fchip').classList.contains('up')")
    if not ups or ups[0].get("fname") != pdf["name"] or "png" in ups[0]:
        fail("#774 upload request: %r" % [list(x) for x in ups])
    snap_page(page, "774-newissue-file-chip")
    page.click("#npics .fchip .fx")
    until(page, "document.querySelectorAll('#npics .fchip').length==0")
    page.wait_for_timeout(300)
    if [d.get("name") for d in dels] != ["files/file-1-aaaaaa.pdf"]:
        fail("#774 x did not ask the server to delete: %r" % dels)
    page.set_input_files("#npicf", pdf)
    until(page, "document.querySelectorAll('#npics .fchip:not(.up)').length==1")
    page.fill("#ntitle", "with file"); page.click("#ncreate")
    until(page, "document.getElementById('npics').hidden")
    if not news or news[0].get("pics") != ["files/file-1-aaaaaa.pdf"]:
        fail("#774 api/new: %r" % news)
    ctx.close()


def chat_pictures(browser, w=PHONE_W, tag=""):
    """#509 (step 3 of #243): pictures on /chat. /api/chat is held
    (page.route keeps the request open), so the busy state can be
    seen; then it is answered with 413, 400, 500 and 200. On every
    error the text and the pictures stay. History shows the count."""
    import json as J
    ctx = browser.new_context(viewport={"width": w, "height": PHONE_H},
                              locale="en-US")
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"chatpics: {e}"))
    held, posts = [], []
    def hold(r):
        posts.append(J.loads(r.request.post_data))
        held.append(r)
    page.route("**/api/chat", hold)
    page.route("**/api/chat/updates/*", lambda r: r.fulfill(json={"events": []}))
    page.goto(base + "/chat")
    pics = [solid_png(300, (200, 30 * i, 40), "p%d.png" % i) for i in range(6)]
    page.set_input_files("#cpicf", pics[:2])
    until(page, "document.querySelectorAll('#cpics img').length==2")
    page.fill("#q", "what is this?")
    bs = [page.locator("#cpics button >> nth=%d" % i).bounding_box() for i in (0, 1)]
    if any(b["width"] < 44 or b["height"] < 44 for b in bs):
        fail("#509 x button under 44 px: %r" % bs)
    # #512: Picture is a 44 px button in the body font; the subtitle
    # is not covered by the links; a tap on a thumbnail's center hits
    # the picture, not its x
    pol = page.evaluate("""(() => {const g=i=>document.querySelector(i),
      p=g('#cpic'),s=g('#chathdr small').getBoundingClientRect(),
      im=g('#cpics img').getBoundingClientRect(),
      c=document.elementFromPoint(im.left+im.width/2,im.top+im.height/2);
      return [p.getBoundingClientRect().height,getComputedStyle(p).fontSize
        ==getComputedStyle(document.body).fontSize,
        s.bottom<=g('#links').getBoundingClientRect().top+0.5,
        c&&c.tagName]})()""")
    if pol[0] < 44 or pol[1:] != [True, True, "IMG"]:
        fail("#512 chat polish [Picture h, body font, subtitle shown, "
             "center hit]: %r" % pol)
    # #cfoot still resizes: --fh follows its height (taller with pictures)
    page.wait_for_timeout(300)
    fh = page.evaluate("[document.getElementById('cfoot').offsetHeight,"
                       "parseFloat(document.body.style.getPropertyValue('--fh'))]")
    if abs(fh[0] - fh[1]) > 1:
        fail("#509 --fh does not follow #cfoot: %r" % fh)
    snap_page(page, "6c-chat-pictures" + tag)
    page.click("#qsend")
    until(page, "document.getElementById('msg').textContent")
    busy = page.evaluate("[document.getElementById('msg').textContent,"
                         "document.getElementById('qsend').disabled]")
    wait_held(page, held)  # #867: the route handler runs later
    if busy != ["sending 2 attachments...", True] or not held:
        fail("#509 busy state: %r held=%d" % (busy, len(held)))
    if posts and (len(posts[0]["pngs"]) != 2 or posts[0]["text"] != "what is this?"):
        fail("#509 request body: %d pngs, text %r" % (len(posts[0]["pngs"]), posts[0]["text"]))
    # #1151: the disabled Ask button must look disabled, not only be
    look = page.evaluate("""(() => {const b=document.getElementById('qsend'),
      c=getComputedStyle(b);return [b.getAttribute('aria-disabled'),
      parseFloat(c.opacity)<0.7,c.cursor]})()""")
    if look != ["true", True, "not-allowed"]:
        fail("#1151 sending Ask button [aria-disabled, dimmed, cursor]: %r" % look)
    snap_page(page, "6d-chat-sending" + tag)
    def answer(status, body):
        wait_held(page, held)  # #867: not before the handler ran
        held.pop().fulfill(status=status, json=body)
        until(page, "!document.getElementById('qsend').disabled")
        return page.evaluate("[document.getElementById('msg').textContent,"
                             "document.getElementById('q').value,"
                             "document.querySelectorAll('#cpics img').length]")
    for status, body, want in (
            (413, {"error": "too big"}, "picture too big"),
            (400, {"error": "max 5 pictures"}, "max 5"),
            (500, {"error": "boom"}, "failed: boom")):
        got = answer(status, body)
        if want not in got[0] or got[1] != "what is this?" or got[2] != 2:
            fail("#509 error %d: %r" % (status, got))
        if status == 413:
            snap_page(page, "6e-chat-too-big" + tag)
        page.click("#qsend")
        until(page, "document.getElementById('qsend').disabled")
    sid = "50950950-9509-4509-8509-509509509509"
    got = answer(200, {"answer": "A picture of red.", "sid": sid, "routed": ""})
    if got[1] != "" or got[2] != 0:
        fail("#509 after success text/pictures not cleared: %r" % got)
    # #1120: one question, three failed sends, one good send: one
    # "you" bubble with the picture count (a failed send left one each)
    ub = page.evaluate("[...document.querySelectorAll('#chatlog .c.user')].map(d=>d.textContent)")
    if len(ub) != 1 or "[2 pictures]" not in ub[0]:
        fail("#1120 user bubbles after 3 errors + 1 send%s: %r" % (tag, ub))
    snap_page(page, "6e2-chat-answered" + tag)
    # more than 5: the page says so and keeps 5
    page.set_input_files("#cpicf", pics[:5])
    until(page, "document.querySelectorAll('#cpics img').length==5")
    page.set_input_files("#cpicf", pics[5:])
    until(page, "document.getElementById('msg').textContent=='max 5 pictures'")
    n = page.locator("#cpics img").count()
    if n != 5:
        fail("#509 %d thumbnails after 6 files, want 5" % n)
    ctx.close()
    # history shows the count (pics: N) after a reload
    ctx = browser.new_context(viewport={"width": w, "height": PHONE_H},
                              locale="en-US")
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"chatpics: {e}"))
    hist = {"turns": [{"q": "look", "a": "A1", "ts": 1, "pics": 2},
                      {"q": "again", "a": "A2", "ts": 2, "pics": 1},
                      {"q": "plain", "a": "A3", "ts": 3}], "total": 3}
    page.route("**/api/chat/history/" + sid, lambda r: r.fulfill(json=hist))
    page.route("**/api/chat/updates/" + sid, lambda r: r.fulfill(json={"events": []}))
    page.add_init_script("localStorage.setItem('sid','%s')" % sid)
    page.goto(base + "/chat")
    until(page, "document.querySelectorAll('#chatlog .c').length>=6")
    users = page.evaluate("[...document.querySelectorAll('#chatlog .c.user')].map(d=>d.textContent)")
    if ["[2 pictures]" in users[0], "[1 picture]" in users[1], "[" in users[2]] != [True, True, False]:
        fail("#509 history picture count: %r" % users)
    # #514: reply buttons in bubbles are 44 px, body font
    rb = page.evaluate("""[...document.querySelectorAll('#chatlog button.quote')].map(b=>[b.getBoundingClientRect().height,
      getComputedStyle(b).fontSize==getComputedStyle(document.body).fontSize])""")
    if not rb or any(r[0] < 44 or not r[1] for r in rb):
        fail("#514 reply buttons [height, body font]: %r" % rb)
    snap_page(page, "6f-chat-history-pictures" + tag)
    ctx.close()

def claude_card(browser):
    # #387: an issue Claude opened (label by-claude, untagged body)
    # shows its body as Claude's left bubble, with the body's ask
    # marker as suggestion buttons (conversation view, phone size).
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                              device_scale_factor=2)
    ctx.add_init_script("localStorage.setItem('seen2','1');"
                        "localStorage.setItem('conv','1')")
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"#387: {e}"))
    page.goto(base + "/?open=13")
    page.wait_for_selector("#comments .c >> text=Proposal")
    page.wait_for_selector("#ask button")
    r = page.evaluate("()=>{const c=document.querySelector('#comments .c'),"
                      "b=document.getElementById('comments').getBoundingClientRect(),"
                      "x=c.getBoundingClientRect();return [c.classList.contains('claude'),"
                      "Math.round(x.left-b.left),Math.round(b.right-x.right),"
                      "[...document.querySelectorAll('#ask button:not(.skip)')]"
                      ".map(e=>e.textContent)]}")
    # "no" is not a button (A1: the user types it in the box)
    if not (r[0] and r[1] < r[2] and r[3] == ["yes", "Explain first"]):
        fail(f"#387 by-claude body not a left Claude bubble with yes: {r}")
    snap_page(page, "light-13-claude-card")
    ctx.close()

SCHED_FROM = 1768226400  # Mon 12 Jan 2026 14:00 UTC: F in take-screenshots.sh
GRID_VIEWS = ("week", "month", "year")  # #518
CAL_VIEWS = ("5m", "30m", "1h", "6h", "12h", "24h", "72h")  # step 2 rows views


def calendar_rows(browser):
    """#513 (part of #237): each rows view of the schedule calendar on
    fixed sample jobs (take-screenshots.sh sched.py), light and dark.
    Per view: the view bar marks it, at least one time row lists a
    job, the page fits the phone, "later" moves the window and
    "< earlier" then shows the very same page text again."""
    for mode in ("light", "dark"):
        ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                                  color_scheme=mode, locale="en-US")
        ctx.add_init_script(f"localStorage.setItem('mode','{mode}')")
        page = ctx.new_page()
        page.on("pageerror", lambda e, m=mode: errors.append(f"513 {m}: {e}"))
        for i, v in enumerate(CAL_VIEWS):
            page.goto(f"{base}/schedule?view={v}&from={SCHED_FROM}")
            cur = page.inner_text("nav.sv a[aria-current]")
            if cur != v:
                fail(f"#513 {v}: view bar marks {cur!r}")
            n = page.locator("body.sched h2 + ul.sj > li").count()
            if n < 1:
                fail(f"#513 {v} ({mode}): no rows with jobs")
            if page.evaluate("document.documentElement.scrollWidth") > PHONE_W:
                fail(f"#513 {v} ({mode}): wider than the phone")
            snap_page(page, f"{mode}-26{'abcdefg'[i]}-calendar-{v}")
            before = page.inner_text("body")
            with page.expect_navigation():
                page.click("p.snav a:has-text('later')")
            if page.inner_text("body") == before:
                fail(f"#513 {v}: later shows the same window")
            with page.expect_navigation():
                page.click("p.snav a:has-text('earlier')")
            back = page.inner_text("body")
            if back != before:
                d = [(a, b) for a, b in zip(before.split("\n"), back.split("\n")) if a != b]
                fail(f"#513 {v}: later then earlier is not the same window: {d[:1]}")
        ctx.close()


GRID_ZOOM = {"week": "1h", "month": "24h", "year": "month"}  # finer view of a cell


def calendar_grids(browser):
    """#518 (part of #237): the week, month and year grid views on the
    same sample jobs as calendar_rows, light and dark. Per view: the
    view bar marks it, the grid fits the phone, a failed job shows red
    plus the word FAILED, tapping a cell opens the finer view at that
    cell's start, and "later" then "earlier" shows the same page."""
    for mode in ("light", "dark"):
        ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                                  color_scheme=mode, locale="en-US")
        ctx.add_init_script(f"localStorage.setItem('mode','{mode}')")
        page = ctx.new_page()
        page.on("pageerror", lambda e, m=mode: errors.append(f"518 {m}: {e}"))
        for i, v in enumerate(GRID_VIEWS):
            tag = f"#518 {v} ({mode})"
            url = f"{base}/schedule?view={v}&from={SCHED_FROM}"
            page.goto(url)
            cur = page.inner_text("nav.sv a[aria-current]")
            if cur != v:
                fail(f"{tag}: view bar marks {cur!r}")
            if page.locator("table.grid td").count() < 12:
                fail(f"{tag}: no grid cells")
            # nothing wider than the phone: page and grid
            if page.evaluate("document.documentElement.scrollWidth") > PHONE_W:
                fail(f"{tag}: wider than the phone")
            if page.evaluate("document.querySelector('table.grid').getBoundingClientRect().right") > PHONE_W:
                fail(f"{tag}: grid wider than the phone")
            # #1009: the repeats list is folded: grid top <= 400 (the page chrome above is about 340 px), a red
            # FAILED chip on the row, tap opens, the state is remembered
            top = page.evaluate("document.querySelector('table.grid').getBoundingClientRect().top")
            if top > 400:
                parts = page.evaluate("""() => ['body>h1', 'body>a', 'body>p', 'nav.sv', '#sjfold', 'table.grid'].map(q => {
                    const r = document.querySelector(q).getBoundingClientRect();
                    return q + ' top ' + Math.round(r.top) + ' h ' + Math.round(r.height)})""")
                fail(f"#1009 {tag}: grid top {top:.0f} > 400 ({'; '.join(parts)})")
            if page.evaluate("document.getElementById('sjfold').open"):
                fail(f"#1009 {tag}: list not folded by default")
            chip = page.locator("#sjfold summary .jfbad")
            if chip.count() != 1 or "FAILED" not in chip.inner_text():
                fail(f"#1009 {tag}: no FAILED chip on the folded row")
            elif chip.evaluate("e => getComputedStyle(e).color") == page.evaluate("getComputedStyle(document.body).color"):
                fail(f"#1009 {tag}: FAILED chip is not red")
            page.click("#sjfold summary")
            if not page.is_visible("ul.sj.rep li"):
                fail(f"#1009 {tag}: tap on the row does not open the list")
            for _ in range(30):  # poll by evaluate: CSP blocks wait_for_function (#120)
                if page.evaluate("localStorage.getItem('sjopen')") == '1':
                    break
                page.wait_for_timeout(100)
            page.reload()
            if not page.is_visible("ul.sj.rep li"):
                fail(f"#1009 {tag}: open state not remembered")
            # failed run: the word FAILED and a colour unlike the text
            bad = page.locator("ul.rep li.bad, table.grid td.bad a")
            if bad.count() < 1:
                fail(f"{tag}: no failed run shown")
            else:
                txt = " ".join(bad.all_inner_texts()) + " " + " ".join(
                    x.get_attribute("aria-label") or "" for x in bad.all())
                if "FAILED" not in txt:
                    fail(f"{tag}: failed run lacks the word FAILED: {txt[:80]!r}")
                col = bad.first.evaluate("e => getComputedStyle(e.querySelector('b') || e).color")
                fg = page.evaluate("getComputedStyle(document.body).color")
                if col == fg:
                    fail(f"{tag}: failed run is not red (color {col})")
            page.click("#sjfold summary")  # fold again for the snapshot
            for _ in range(30):  # poll by evaluate: CSP blocks wait_for_function (#120)
                if page.evaluate("localStorage.getItem('sjopen')") == '0':
                    break
                page.wait_for_timeout(100)
            page.reload()
            if page.is_visible("ul.sj.rep li"):
                fail(f"#1009 {tag}: fold not remembered")
            snap_page(page, f"{mode}-27{'abc'[i]}-calendar-{v}")
            # later then earlier: the same window again
            before = page.inner_text("body")
            with page.expect_navigation():
                page.click("p.snav a:has-text('later')")
            if page.inner_text("body") == before:
                fail(f"{tag}: later shows the same window")
            with page.expect_navigation():
                page.click("p.snav a:has-text('earlier')")
            if page.inner_text("body") != before:
                fail(f"{tag}: later then earlier is not the same window")
            # tap a cell with runs: the finer view at that cell's time
            page.goto(url)
            cell = page.locator("table.grid td:not(.z) a").first
            m = re.search(r"view=(\w+)&from=(\d+)", cell.get_attribute("href") or "")
            if not m or m.group(1) != GRID_ZOOM[v]:
                fail(f"{tag}: cell link is {cell.get_attribute('href')!r}, want view {GRID_ZOOM[v]}")
                continue
            with page.expect_navigation():
                cell.click()
            cur = page.inner_text("nav.sv a[aria-current]")
            if cur != GRID_ZOOM[v]:
                fail(f"{tag}: cell tap opened {cur!r}, want {GRID_ZOOM[v]}")
            if f"from={m.group(2)}" not in page.url:
                fail(f"{tag}: cell tap lost the cell's time: {page.url}")
        ctx.close()


def needs_groups(browser):
    """#582 (0069): the list shows both group headers, "Needs approval"
    (card #1 in Pending approval) above "Needs decision" (#2 waits on
    the user). The fake board file is changed for this shot and put
    back after. A stronger dot marks an unread approval row."""
    f = os.path.join(os.environ["STATE_DIR"], "board-snapshot.txt")
    old = open(f).read()
    open(f, "w").write(old.replace("#1 [Next]", "#1 [Pending approval]"))
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                              device_scale_factor=2)
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"#582: {e}"))
    try:
        page.goto(base + "/")
        page.wait_for_selector("#list li.grp[data-g='Needs approval']")
        G = page.eval_on_selector_all(
            "#list li.grp", "e=>e.map(s=>s.dataset.g)")
        if "Needs decision" not in G or G.index("Needs approval") > G.index("Needs decision"):
            fail(f"#582 list groups {G}, want Needs approval first")
        if page.locator("#list li:not(.grp):has-text('needs you')").count() != 1:
            fail("#582 the Waiting card is not listed")
        if "Needs you" in page.inner_text("#list"):
            fail("#582 old name Needs you still shown")
        page.screenshot(path=os.path.join(out, "light-15-needs-groups.png"))
    finally:
        ctx.close()
        open(f, "w").write(old)


def page_scripts_load(browser):
    """#1128: no page script may throw on load (a throw in top.js
    stopped the rest of the page script and broke every click), and a
    new-login banner shows on the list page without covering the page
    for good (it hides itself)."""
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H})
    page = ctx.new_page()
    errs = []
    page.on("pageerror", lambda e: errs.append(str(e)[:200]))
    try:
        for path in ("/", "/chat", "/sketch", "/alerts"):
            page.goto(base + path)
            page.wait_for_timeout(500)
        if errs:
            fail(f"#1128 page script threw on load: {errs[:3]}")
        ev = ('{"latest":"2026-12-17T09:00:00Z","events":[{"kind":"SSH",'
              '"key":"alice","at":"2026-12-17T09:00:00Z","url":"u","n":1}]}')
        page.route("**/api/alerts-new*", lambda r: r.fulfill(
            status=200, content_type="application/json", body=ev))
        page.add_init_script("localStorage.setItem('alertseen','2026-12-17T08:00:00Z')")
        page.goto(base + "/")
        page.wait_for_selector("#lbanner:not([hidden])", timeout=5000)
        if "alice" not in page.inner_text("#lbanner"):
            fail("#1128 banner text lacks the key")
        if errs:
            fail(f"#1128 page script threw with banner: {errs[:3]}")
    finally:
        ctx.close()


def header_taps(browser):
    """#3978 (#3913): the one header on the list, a case, chat, sketch,
    alerts and a wiki page, at 390x844 (the plan's phone) and 375: home
    link there, the row on one line and left of "?", a home tap goes
    to the app root. No page has a theme button (#4776). The list and
    a wiki page have the same wiki/sketch/chat row.
    Picture of each: hdr-390-NAME.png."""
    import mimetypes
    from urllib.parse import urlparse
    here = os.path.dirname(os.path.abspath(__file__))
    wv = os.path.join(here, "..", "..", "wiki-viewer")
    sys.path.insert(0, os.path.join(here, ".."))
    from page_header import page_header
    wiki_page = ('<!DOCTYPE html><html><head><meta charset="utf-8">'
                 '<meta name="viewport" content="width=device-width, initial-scale=1">'
                 '<link rel="stylesheet" href="wiki.css"><script src="theme.js"></script></head>'
                 '<body><div id="topbar">' + page_header("Wiki", home="../", links=True)
                 + '</div><h1 class="title">A</h1><p>hi</p></body></html>')
    def wiki_route(r):
        n = r.request.url.split("?")[0].rsplit("/", 1)[1]
        if n in ("wiki.css", "theme.js"):
            return r.fulfill(path=os.path.join(wv, n),
                             content_type=mimetypes.guess_type(n)[0] or "text/plain")
        r.fulfill(body=wiki_page, content_type="text/html")
    for w in (390, PHONE_W):
        ctx = browser.new_context(viewport={"width": w, "height": PHONE_H}, locale="en-US")
        page = ctx.new_page()
        page.on("pageerror", lambda e: errors.append(f"hdr: {e}"))
        page.route("**/wiki/**", wiki_route)
        try:
            for name, path in (("list", "/"), ("case", "/"), ("chat", "/chat"),
                               ("sketch", "/sketch"), ("alerts", "/alerts"),
                               ("wiki", "/wiki/a.html")):
                where = f"#3978 {name} at {w}"
                page.goto(base + path)
                if name in ("list", "case"):
                    page.wait_for_selector("#list li")
                if name == "case":
                    page.click("#list li:not(.grp):has-text('needs you')")
                    page.wait_for_selector("#modal:not([hidden])")
                page.wait_for_selector("#apphdr #home")
                if page.query_selector("#theme"):
                    fail(f"{where}: theme button present (#4776)")
                if name in ("list", "wiki") and not page.is_visible("#links #chatlink"):
                    fail(f"{where}: no wiki/sketch/chat row")
                g = page.evaluate("""(()=>{const r=s=>{const e=document.querySelector(s);
                    return e&&e.offsetParent?e.getBoundingClientRect():null};
                    const h=document.getElementById('apphdr'),t=r('#new')||r('#home'),
                    q=r('#help'),hm=r('#home');
                    return {over:h.scrollWidth>h.clientWidth,tr:t.right,tl:t.left,
                    hh:h.getBoundingClientRect().height,
                    hq:q?q.left:null,hy:hm.top+hm.height/2,ty:t.top+t.height/2,
                    ky:document.documentElement.scrollWidth}})()""")
                if g["over"] or g["ky"] > w:
                    fail(f"{where}: header row overflows: {g}")
                if g["tl"] < 0 or g["tr"] > w:
                    fail(f"{where}: header end off screen: {g}")
                if g["hq"] is not None and g["tr"] > g["hq"] + 1:
                    fail(f"{where}: header end runs under ?: {g}")
                if name == "list" and (abs(g["hy"] - g["ty"]) > 8 or g["hh"] > 70):
                    fail(f"{where}: header row not one line: {g}")
                if w == 390:
                    page.wait_for_timeout(300)
                    page.screenshot(path=os.path.join(out, f"hdr-390-{name}.png"))
                page.click("#home", force=True)
                page.wait_for_timeout(500)
                if name not in ("list", "case") and urlparse(page.url).path != "/":
                    fail(f"{where}: home tap went to {page.url}")
        finally:
            ctx.close()


def idle_worker(browser):
    """#463: a worker whose card left Now (claude2 on #2, Waiting on
    user in the fake board) shows as idle at the top, with no task or
    step. Real server path (status_blocks), so the files go into the
    server's STATE_DIR; removed again after the shot."""
    st = os.path.join(os.environ["STATE_DIR"], "status")
    now = time.time()
    with open(os.path.join(st, "claude2.json"), "w") as f:
        json.dump({"name": "claude2", "time": now, "text": "Opening the PR"}, f)
    with open(os.path.join(st, "claude2.task"), "w") as f:
        json.dump({"time": now, "task": "#2 Opening the PR"}, f)
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                              device_scale_factor=2)
    ctx.add_init_script("localStorage.setItem('seen2','1')")
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"#463: {e}"))
    try:
        page.goto(base + "/")
        page.wait_for_selector("#cstat >> text=claude2: idle since")
        t = page.evaluate("document.getElementById('cstat').innerText")
        if "Opening the PR" in t:
            fail(f"#463 idle worker still shows its step: {t!r}")
        page.screenshot(path=os.path.join(out, "light-14-idle-worker.png"))
    finally:
        ctx.close()
        for n in ("claude2.json", "claude2.task"):
            os.remove(os.path.join(st, n))

def now_count(browser):
    """#643: 5 workers, each with a fresh status block attached above
    its Now card: the header reads "Now (5)", not 10. The reload
    "drop" can leave class "drop" on the blocks ("cb drop"), so a later
    filter() (here: a search typed and cleared) must still skip them.
    The class only sticks when no animationend fires (#133 cleanup).
    Reduced motion (animation:none) makes that certain, and the
    refresh tap runs drop() after attach() put the blocks in #nowl;
    a timed wait on the normal animation missed it in CI."""
    ws = ["claude", "claude2", "claude3", "claude4", "claude5"]
    def sts(r):
        r.fulfill(json={"lines": [], "pending": [], "stop": {
            "on": False, "since": "", "state": "", "detail": "",
            "one": {}}, "blocks": [{"name": w, "task": "#%d x" % k,
            "step": "Writing tests", "idle": ""}
            for k, w in enumerate(ws)]})
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                              device_scale_factor=2,
                              reduced_motion="reduce")
    ctx.add_init_script("localStorage.setItem('seen2','1')")
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"#643: {e}"))
    try:
        # the base fake board has only 3 open cards (#1 #2 #4), so
        # build 5 from the first row; zip() over d[:5] left claude4/5
        # without a card and their blocks never reached #nowl (CI).
        # #867: fetched once here, not in the route: the tap's
        # ?fresh=1 reply must land at once (lib/now_route.py).
        r0 = page.request.get(base + "/api/list")
        if not r0.ok:
            raise RuntimeError("#643 GET /api/list: %s" % r0.status)
        page.route("**/api/list*", now_list_handler(r0.json()[0], ws))
        page.route("**/api/status*", sts)
        page.goto(base + "/")
        page.wait_for_selector("#nowl .cb[data-w=claude5]")  # attach()
        page.evaluate("document.getElementById('refresh').click()")
        page.wait_for_selector("#nowl .cb.drop")  # drop() on blocks
        page.wait_for_timeout(1000)  # list fetch answers, 2nd drop()
        page.fill("#sq", "x"); page.fill("#sq", "")  # re-run filter()
        h = page.evaluate("""[document.querySelector('#nowl .grp')
          .textContent, document.querySelectorAll('#nowl>li:not(.grp)'
          +':not([hidden])').length, document.querySelectorAll(
          '#nowl .cb.drop').length, document.querySelectorAll(
          '#nowl .cb:not([hidden])').length]""")
        if "(5)" not in h[0] or h[1] != 5 or h[3] != 5:
            fail(f"#643 Now header/rows/blocks, want (5)/5/5: {h!r}")
        if not h[2]:
            fail("#643 fixture missed the drop path (no .cb.drop)")
        page.screenshot(path=os.path.join(out, "light-16-now-count.png"))
    finally:
        ctx.close()

def network_drop(browser):
    """#679: fetch() of the list is aborted once (Safari: TypeError
    "Load failed"). No unhandledrejection, no client-error POST, the
    cached rows stay, the retry hint shows, and the next refresh
    loads the list again."""
    posts, lists, stats = [], [], []
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                              reduced_motion="reduce")
    ctx.add_init_script("localStorage.setItem('seen2','1');"
                        "window.__ur=0;addEventListener("
                        "'unhandledrejection',function(){window.__ur++})")
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"#679: {e}"))
    page.on("request", lambda r: posts.append(r.url)
            if r.method == "POST" and "api/client-error" in r.url else None)
    page.on("response", lambda r: lists.append(r.status)
            if "api/list" in r.url else None)
    page.on("response", lambda r: stats.append(r.status)
            if "api/status" in r.url else None)
    try:
        page.goto(base + "/"); page.wait_for_selector("#list li")
        n = page.locator("#list li").count()
        hit = []
        def drop_once(r):
            hit.append(1); r.abort("internetdisconnected")
        page.route("**/api/list*", drop_once, times=1)
        page.evaluate("document.getElementById('refresh').click()")
        for _ in range(30):  # no wait_for_function: CSP blocks it (#120)
            if hit:
                break
            page.wait_for_timeout(100)
        if not hit:
            fail("#679 the list request was never aborted")
        # load() also calls cstat(); a good api/status answer
        # redraws #cstat. The hint must survive that: wait for a
        # status answer that came after the drop, then look.
        sb = len(stats)
        for _ in range(50):
            if len(stats) > sb:
                break
            page.wait_for_timeout(100)
        if len(stats) <= sb:
            fail("#679 no api/status answer after the drop")
        page.wait_for_timeout(300)  # let the redraw run
        try:
            page.wait_for_selector("#cstat .retry", state="visible",
                                   timeout=3000)
        except Exception:
            fail("#679 no retry hint after the dropped list fetch")
        page.wait_for_timeout(500)  # let a client-error POST happen
        if page.evaluate("window.__ur"):
            fail("#679 unhandledrejection after a dropped list fetch")
        if posts:
            fail("#679 client-error POST after a network drop: %r" % posts)
        if page.locator("#list li").count() != n:
            fail("#679 rows lost after the drop")
        before = len(lists)
        page.evaluate("document.getElementById('refresh').click()")
        for _ in range(30):
            if len(lists) > before:
                break
            page.wait_for_timeout(100)
        if len(lists) <= before or lists[-1] != 200:
            fail("#679 no good list answer on the next refresh: %r" % lists)
        if page.evaluate("window.__ur") or posts:
            fail("#679 error reported after recovery")
    finally:
        ctx.close()

def list_error_reply(browser):
    """#796: an error reply (401 JSON) is never cached or shown as the
    list. A poisoned cache ({"error":..}) is dropped on load. No JS
    error, no client-error POST, the rows stay."""
    posts = []
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                              reduced_motion="reduce")
    ctx.add_init_script("localStorage.setItem('seen2','1');")
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"#796: {e}"))
    page.on("request", lambda r: posts.append(r.url)
            if r.method == "POST" and "api/client-error" in r.url else None)
    try:
        page.goto(base + "/"); page.wait_for_selector("#list li")
        n = page.locator("#list li").count()
        good = page.evaluate("localStorage.getItem('list')")
        hit = []
        def err_once(r):
            hit.append(1)
            r.fulfill(status=401, content_type="application/json",
                      body='{"error":"login"}')
        page.route("**/api/list*", err_once, times=1)
        page.evaluate("document.getElementById('refresh').click()")
        for _ in range(30):
            if hit:
                break
            page.wait_for_timeout(100)
        if not hit:
            fail("#796 the list request was never answered with 401")
        page.wait_for_timeout(500)
        if page.evaluate("localStorage.getItem('list')") != good:
            fail("#796 error reply replaced the cached list")
        if page.locator("#list li").count() != n:
            fail("#796 rows lost after a 401 list reply")
        # poisoned cache from an older build: dropped, page still loads
        page.evaluate("localStorage.setItem('list','{\"error\":\"login\"}')")
        page.reload(); page.wait_for_selector("#list li")
        if page.locator("#list li").count() != n:
            fail("#796 list missing after a poisoned cache")
        if (page.evaluate("localStorage.getItem('list')") or "").startswith("{"):
            fail("#796 poisoned cache still stored")
        if posts:
            fail("#796 client-error POST: %r" % posts)
    finally:
        ctx.close()

def live_input(browser):
    """#187 login view: tap the frame -> a tap request with the
    fractions of where the finger was; typed text: hidden box,
    sent on Send, box cleared. A fresh frame is written first
    (older than 15 s counts as browser off)."""
    import datetime, json, struct, zlib, time
    d, req = os.environ["COMMS_LIVE_DIR"], os.environ["INPUT_REQ"]
    w, h = 400, 800
    def ch(t, b): return struct.pack(">I", len(b)) + t + b + struct.pack(">I", zlib.crc32(t + b))
    raw = b"".join(b"\0" + bytes((40 + y // 4, 90, 160)) * w for y in range(h))
    with open(os.path.join(d, "live.jpg"), "wb") as f:  # PNG bytes: Chrome sniffs the type
        f.write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                + ch(b"IDAT", zlib.compress(raw)) + ch(b"IEND", b""))
    t = datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds")
    with open(os.path.join(d, "live.json"), "w") as f:
        json.dump({"url": "https://a.example/login", "time": t}, f)
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                              locale="en-US", timezone_id="America/Chicago")
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"live: {e}"))
    page.goto(base + "/live")
    page.wait_for_selector("#limg:not([hidden])", timeout=10000)
    for _ in range(50):  # no wait_for_function: CSP blocks it (#120)
        if page.evaluate("document.getElementById('limg').naturalWidth"):
            break
        page.wait_for_timeout(100)
    b = page.locator("#limg").bounding_box()
    page.mouse.click(b["x"] + b["width"] * .25, b["y"] + b["height"] * .5)
    page.wait_for_selector("#lmsg >> text=done", timeout=5000)
    r = json.load(open(req))
    if r.get("do") != "tap" or abs(r["fx"] - .25) > .02 or abs(r["fy"] - .5) > .02 \
            or r.get("url") != "https://a.example/login" or r.get("ft") is not None:
        fail(f"#187 tap request: {r}")
    if page.get_attribute("#ltext", "type") != "password":
        fail("#187 text box not hidden by default")
    time.sleep(0.3)  # app rate limit 200 ms
    page.fill("#ltext", "hunter2-sample")
    snap_page(page, "21-live-input-187")
    page.evaluate("document.getElementById('lmsg').textContent=''")
    page.click("#lsend")
    page.wait_for_selector("#lmsg >> text=done", timeout=5000)
    r = json.load(open(req))
    if r != {"do": "keys", "text": "hunter2-sample", "addr": "127.0.0.1"}:
        fail(f"#187 keys request: {r}")
    if page.input_value("#ltext") != "":
        fail("#187 text box not cleared after Send")
    page.uncheck("#lsec")
    if page.get_attribute("#ltext", "type") != "text":
        fail("#187 Hide off: box still hidden")
    snap_page(page, "21b-live-after-send-187")
    ctx.close()

def scrolled_refresh(browser):
    """#196: scrolled down the list, tap refresh: the rows in view
    stay in view and every one of them falls into place (not only
    the top few). The animations are paused and stepped 100 ms at a
    time (10 frames per second); each frame is saved as a PNG."""
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                              locale="en-US", timezone_id="America/Chicago")
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"196: {e}"))
    open(os.environ["GH_MANY"], "w").close()
    try:
        page.goto(base + "/")
        page.wait_for_selector("#list li")
        page.click("#refresh")  # server list cache -> 40 more cards
        page.wait_for_selector("#list li >> text=queued card 39")
        page.wait_for_timeout(1500)  # first drop ends
        page.evaluate("scrollTo(0,1500)")
        page.wait_for_timeout(500)  # #214 search bar settles
        # rows on screen: text, top; read before the tap
        q = ("[...document.querySelectorAll('#nowl>li,#pins>li,#list>li')]"
             ".filter(e=>{let r=e.getBoundingClientRect();return r.height"
             "&&r.bottom>0&&r.top<innerHeight})")
        before = page.evaluate(q + ".map(e=>[e.textContent,"
                               "Math.round(e.getBoundingClientRect().top)])")
        y0 = page.evaluate("scrollY")
        page.screenshot(path=os.path.join(out, "196-0-before-tap.png"))
        # v7: the drop starts at the tap; hold the list fetch so only
        # that drop is stepped (its re-drop shifts delays negative).
        page.evaluate("(f=>window.fetch=u=>/api\\/list/.test(u)?"
                      "new Promise(()=>{}):f(u))(window.fetch)")
        page.click("#refresh")
        page.wait_for_selector("#list>.drop")
        sbd = page.evaluate("document.getElementById('sbar')"
                            ".classList.contains('drop')")
        # Seeking a row back from its active phase to its delay fires
        # animationend (CSS Animations 2, event dispatch), and the app
        # then drops the class: block that event while stepping.
        dbg = page.evaluate("(()=>{let A=document.getAnimations();A.forEach("
                            "a=>a.pause());addEventListener('animationend',"
                            "e=>e.stopPropagation(),true);return A.map(a=>["
                            "a.effect.target.textContent.slice(-8),"
                            "Math.round(a.currentTime),a.effect.target.style."
                            "animationDelay])})()")
        end = page.evaluate("Math.max(...document.getAnimations().map("
                            "a=>a.effect.getComputedTiming().endTime))")
        y1 = page.evaluate("scrollY")
        rows = ("(T=>[...document.querySelectorAll('#nowl>li,#pins>li,"
                "#list>li')].filter(e=>e.offsetHeight&&"
                "T.includes(e.textContent)))")
        tops = []
        for f in range(int(end // 100) + 2):  # past the end: settled
            page.evaluate("t=>document.getAnimations().forEach(a=>"
                          "a.currentTime=t)", f * 100)
            page.screenshot(path=os.path.join(out, f"196-frame-{f:02d}.png"))
            # Exact top, not rounded: a row at -0.3 is above the screen
            # but Math.round gives -0, which fails "top < 0" (#4274).
            tops.append(page.evaluate(rows + "(%s).map(e=>[e.textContent,"
                                      "e.classList.contains('drop'),"
                                      "e.getBoundingClientRect().top])"
                                      % json.dumps([t for t, _ in before])))
        f0, fe = tops[0], tops[-1]
        want = dict(before)
        if len(before) < 8 or abs(y1 - y0) > 2:
            fail(f"#196 setup: {len(before)} rows, scrollY {y0}->{y1}")
        elif len(f0) != len(before) or not all(d for _, d, _ in f0):
            fail(f"#196 rows in view not all dropping: {f0} {dbg}")
        elif not all(top < 0 for _, _, top in f0):
            fail(f"#196 frame 0: rows not above the screen: {f0}")
        elif not sbd:
            fail("#133 v7 scrolled down: search bar did not fall")
        elif any(abs(top - want[t]) > 2 for t, _, top in fe):
            fail(f"#196 rows not back in place: {fe} vs {before}")
        else:
            print(f"#196 ok: {len(before)} rows in view all fell, "
                  f"{len(tops)} frames, scrollY {y0}->{y1}", flush=True)
    finally:
        os.remove(os.environ["GH_MANY"])
        ctx.close()

def scrolled_refresh_new_data(browser):
    """#196 recheck after #133 v7: same as scrolled_refresh, but the
    list fetch is not held. A new card waits on the server (GH_NEW,
    like the user's new ticket) and the reply lands 250 ms after the
    tap, mid-fall: show() redraws every row, drop(t) runs again. The
    rows in view must still all fall into place, scroll kept. drop()
    re-run is caught (MutationObserver) and every animation paused, so
    the frames are exact (10 per second)."""
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                              locale="en-US", timezone_id="America/Chicago")
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"196b: {e}"))
    open(os.environ["GH_MANY"], "w").close()
    try:
        page.goto(base + "/")
        page.wait_for_selector("#list li")
        page.click("#refresh")
        page.wait_for_selector("#list li >> text=queued card 39")
        page.wait_for_timeout(1500)
        page.evaluate("scrollTo(0,1500)")
        page.wait_for_timeout(500)
        q = ("[...document.querySelectorAll('#nowl>li,#pins>li,#list>li')]"
             ".filter(e=>{let r=e.getBoundingClientRect();return r.height"
             "&&r.bottom>0&&r.top<innerHeight})")
        before = page.evaluate(q + ".map(e=>e.textContent)")
        y0 = page.evaluate("scrollY")
        page.screenshot(path=os.path.join(out, "196b-0-before-tap.png"))
        open(os.environ["GH_NEW"], "w").close()  # fresh data differs
        # app.js is one closure, so drop() cannot be wrapped. The
        # redraw replaces #list's children; a MutationObserver runs
        # as a microtask right after that callback (show + drop(t)),
        # so all animations pause the moment the re-drop starts.
        # #867: the reply must land 250 ms after the TAP, not 250 ms
        # after a busy server answers (then g > 400 ms and drop()
        # rightly skips rows already done: a false FAIL). So fetch
        # the fresh list first (lq(true) = api/list?fresh=1) and
        # hand that reply over at tap + 250 ms. The 5 s live poll
        # (plain api/list) is held meanwhile: it would redraw early.
        # __R and __t are set BEFORE fetch is swapped, and read as
        # window.X: a fresh fetch before the tap must not hit an
        # undefined __R or a ReferenceError on __t (review, #867).
        page.evaluate("""(async f=>{
          window.__R=await f('api/list?fresh=1');
          window.__t=performance.now();
          window.fetch=u=>!/api\\/list/.test(u)?f(u):
            /fresh=1/.test(u)?new Promise(s=>setTimeout(
              ()=>s(window.__R.clone()),
              Math.max(0,window.__t+250-performance.now()))):
            new Promise(()=>{});
          return 1})(window.fetch)""")
        page.evaluate("""(()=>{
          document.getElementById('refresh').addEventListener('click',
          ()=>window.__t=performance.now(),true);
          let m=new MutationObserver(()=>{m.disconnect();
          document.getAnimations().forEach(a=>a.pause());
          window.__g=Math.round(performance.now()-window.__t)});
          m.observe(document.getElementById('list'),{childList:true})
          })()""")
        page.click("#refresh")
        for _ in range(50):  # not wait_for_function: CSP (#120)
            if page.evaluate("window.__g!==undefined"):
                break
            page.wait_for_timeout(100)
        g = page.evaluate("__g")
        page.evaluate("addEventListener('animationend',"
                      "e=>e.stopPropagation(),true)")
        y1 = page.evaluate("scrollY")
        redrawn = page.evaluate("document.getElementById('list')"
                                ".textContent.includes('brand new')")
        # Rows mid-fall sit higher on screen; measure the settled
        # layout with every animation at its end, then step from the
        # landing point. Keep the objects: done ones leave
        # getAnimations().
        c0 = page.evaluate("(window.__A=document.getAnimations())"
                           ".map(a=>a.currentTime)")
        # at landing: rows in view with a drop still running (the
        # bottom ones may be in their last bounce: still moving)
        moving = page.evaluate("document.querySelectorAll('#list>li')"
                               ".length&&__A.filter(a=>a.currentTime<"
                               "a.effect.getComputedTiming().endTime)"
                               ".map(a=>a.effect.target.textContent)")
        end = page.evaluate("Math.max(0,...__A.map(a=>a.effect"
                            ".getComputedTiming().endTime-a.currentTime))")
        page.evaluate("__A.forEach(a=>a.currentTime=a.effect"
                      ".getComputedTiming().endTime)")
        after = page.evaluate(q + ".map(e=>e.textContent)")
        rows = ("(T=>[...document.querySelectorAll('#nowl>li,#pins>li,"
                "#list>li')].filter(e=>e.offsetHeight&&"
                "T.includes(e.textContent)))")
        want = dict(page.evaluate(rows + "(%s).map(e=>[e.textContent,"
                                  "Math.round(e.getBoundingClientRect()"
                                  ".top)])" % json.dumps(after)))
        tops = []
        for f in range(int(end // 100) + 2):
            page.evaluate("([C,t])=>__A.forEach((a,i)=>a.currentTime="
                          "C[i]+t)", [c0, f * 100])
            page.screenshot(path=os.path.join(out, f"196b-frame-{f:02d}.png"))
            tops.append(page.evaluate(rows + "(%s).map(e=>[e.textContent,"
                                      "e.classList.contains('drop'),Math.round("
                                      "e.getBoundingClientRect().top)])"
                                      % json.dumps(after)))
        f0, fe = tops[0], tops[-1]
        kept = len(set(before) & set(after))
        if len(after) < 8 or abs(y1 - y0) > 2 or not redrawn:
            fail(f"#196b setup: {len(after)} rows, scrollY {y0}->{y1}, "
                 f"redrawn {redrawn}")
        elif kept < len(before) - 3:
            fail(f"#196b view jumped: {kept} of {len(before)} rows kept")
        elif len(f0) != len(after) or not all(d for _, d, _ in f0):
            fail(f"#196b rows in view not all falling at landing: {f0}")
        elif not set(after) <= set(moving):
            fail(f"#196b landing: rows in view not moving: "
                 f"{sorted(set(after) - set(moving))}")
        elif any(abs(top - want[t]) > 2 for t, _, top in fe):
            fail(f"#196b rows not back in place: {fe} vs {want}")
        else:
            print(f"#196b ok: data landed {g} ms after the tap, "
                  f"{len(after)} rows in view all falling, {kept} of "
                  f"{len(before)} kept in view, {len(tops)} frames, "
                  f"scrollY {y0}->{y1}", flush=True)
    finally:
        os.remove(os.environ["GH_MANY"])
        if os.path.exists(os.environ["GH_NEW"]):
            os.remove(os.environ["GH_NEW"])
        ctx.close()

def oldest_unread(browser):
    """#257: an issue with unread Claude messages opens with the
    oldest unread one at the top (just under the sticky header).
    Unread = Claude messages after the "seen" marker (#127). Fake #8:
    150 messages, ids 8000+i, Claude wrote m6, m16, ... m146."""
    import urllib.request
    js = urllib.request.urlopen(base + "/app.js").read().decode()
    m = re.search(r"function unreadAt\(cs,mark,more\)\{.*?return -1\}", js, re.S)
    ctx = browser.new_context()
    pg = ctx.new_page()  # about:blank: no app CSP, no app state
    C = [{"id": "body", "who": "user"}, {"id": 1, "who": "claude"},
         {"id": 2, "who": "user"}, {"id": 3, "who": "claude"},
         {"id": 4, "who": "user"}, {"id": 5, "who": "claude"}]
    got = pg.evaluate("([f,C])=>{const u=(0,eval)('('+f+')');return ["
                      "u(C,'5',0),u(C,'3',0),u(C,'',0),u(C,'4',0),"
                      "u(C,'9',2),u(C,'',2),u(C,'1',2),u([],'',0)]}",
                      [m.group(0) if m else "function(){}", C])
    # none read-up-to-last, some (after 3), all, marker on a user
    # message, marker not loaded -> -2 (load more), loaded -> found
    if got != [-1, 5, 1, 5, -2, -2, 3, -1]:
        fail(f"#257 unreadAt cases: {got}")
    ctx.close()
    def case(seen, want):
        ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                                  locale="en-US", timezone_id="America/Chicago")
        lst = json.dumps([{"n": 8, "title": "long", "status": "Queued",
                           "dot": False, "lc": 8146, "p": 1}])
        ctx.add_init_script("localStorage.setItem('seen2','1');"
                            f"localStorage.setItem('list',{json.dumps(lst)});"
                            + (f"localStorage.setItem('seen8','{seen}')" if seen else ""))
        page = ctx.new_page()
        page.on("pageerror", lambda e: errors.append(f"#257: {e}"))
        page.goto(base + "/?open=8")
        J = ("w=>{const B=document.getElementById('scr'),"
             "h=document.getElementById('head').getBoundingClientRect().bottom,"
             "e=[...document.querySelectorAll('#comments .c')]"
             ".find(x=>x.textContent.includes(w));"
             "return [e?Math.round(e.getBoundingClientRect().top-h):null,"
             "B.scrollHeight-B.scrollTop-B.clientHeight,"
             "localStorage.getItem('seen8')]}")
        r = None
        for _ in range(60):  # paging fetches; no wait_for_function (CSP)
            page.wait_for_timeout(200)
            r = page.evaluate(J, want or "m149")
            if want and r[0] is not None and abs(r[0]) <= 2:
                break
            if not want and r[0] is not None and r[1] < 2:
                break
        if want and (r[0] is None or abs(r[0]) > 2):
            fail(f"#257 seen={seen!r}: {want} not at the top: {r}")
        if not want and (r[0] is None or r[1] >= 2):
            fail(f"#257 nothing unread: not at the bottom: {r}")
        if not want:
            # #368: top.js sets --hh (box top) after app.js; when the
            # issue was drawn first, the box shrank and lost the
            # bottom (CI red, 3 px). Force that late resize every run.
            page.evaluate("document.body.style.setProperty('--hh','90px')")
            page.wait_for_timeout(300)
            r2 = page.evaluate(J, "m149")
            if r2[1] >= 2:
                fail(f"#368 nothing unread: header grew, bottom lost: {r2}")
        if r[2] != "8146":
            fail(f"#257 seen={seen!r}: not marked read: {r[2]}")
        snap_page(page, f"22-oldest-unread-{seen or 'none'}-257")
        ctx.close()
    case("8020", "] m26")   # some unread, marker 150 back: pages in
    case("", "] m6")        # all unread (never opened): first Claude
    case("8146", None)      # nothing unread: bottom, as before

def newform_close(browser):
    """#269: conv view (default), an issue open, "?" -> feedback:
    the new issue form's X must not sit under the pinned title bar
    (#208: fixed, z-index 11). Big text (27px) makes the bar tall.
    Points near every corner of the X (20% in: rounded
    corners do not hit) must hit the X itself, and a tap closes
    the form."""
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                              locale="en-US", timezone_id="America/Chicago")
    ctx.add_init_script("localStorage.setItem('textsize','27')")
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"269: {e}"))
    page.goto(base + "/")
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#modal", state="visible")
    page.click("#help"); page.click("#hfeed")
    page.wait_for_selector("#newmodal", state="visible")
    hits = page.evaluate("""()=>{var x=document.getElementById('newclose'),
      r=x.getBoundingClientRect(),o=[];
      [[.2,.2],[.8,.2],[.5,.5],[.2,.8],[.8,.8]].forEach(function(p){
        var e=document.elementFromPoint(r.left+p[0]*r.width,
          r.top+p[1]*r.height);
        o.push(e&&x.contains(e)?'x':(e?(e.id||e.tagName):'none'))});
      return o}""")
    snap_page(page, "23-newform-close-269")
    if any(h != "x" for h in hits):
        fail(f"#269 new issue X covered: {hits}")
    page.click("#newclose", timeout=5000)
    if not page.is_hidden("#newmodal"):
        fail("#269 X did not close the new issue form")
    ctx.close()

def newform_close_matrix(browser):
    """#281: the X of the new issue form must be tappable from every
    way in (list "+", list "?" -> feedback, issue open + "?"), at
    normal and big text, on small and short screens (#269 only
    covered one path). Each corner area must hit the X, the X must
    lie fully on screen, and a tap closes the form."""
    sizes = [("%dx%d" % (PHONE_W, PHONE_H), PHONE_W, PHONE_H), ("320x568", 320, 568),
             ("%dx%d" % (PHONE_H, PHONE_W), PHONE_H, PHONE_W), ("%dx420" % PHONE_W, PHONE_W, 420)]
    for tsz in ("17", "27"):
        for sname, w, h in sizes:
            for way in ("plus", "listq", "issueq"):
                tag = f"{way} text{tsz} {sname}"
                ctx = browser.new_context(viewport={"width": w, "height": h},
                                          locale="en-US",
                                          timezone_id="America/Chicago")
                ctx.add_init_script(
                    f"localStorage.setItem('textsize','{tsz}')")
                page = ctx.new_page()
                page.on("pageerror", lambda e: errors.append(f"281: {e}"))
                page.goto(base + "/")
                def tap(sel, page=page, tag=tag):
                    tap_explain(page, sel, tag, snap_page)  # #867
                if way == "plus":
                    tap("#new")
                else:
                    if way == "issueq":
                        # dispatch: on small screens a sticky bar can
                        # cover the row (not what this test checks)
                        page.locator("#list li:not(.grp):has-text("
                                     "'needs you')").dispatch_event("click")
                        page.wait_for_selector("#modal", state="visible")
                    tap("#help"); tap("#hfeed")
                page.wait_for_selector("#newmodal", state="visible")
                page.wait_for_timeout(100)
                res = page.evaluate("""()=>{var x=document.getElementById('newclose'),
                  r=x.getBoundingClientRect(),o=[];
                  [[.2,.2],[.8,.2],[.5,.5],[.2,.8],[.8,.8]].forEach(function(p){
                    var e=document.elementFromPoint(r.left+p[0]*r.width,
                      r.top+p[1]*r.height);
                    o.push(e&&x.contains(e)?'x':(e?(e.id||e.tagName):'none'))});
                  return {hits:o,on:r.top>=0&&r.left>=0&&
                    r.bottom<=innerHeight&&r.right<=innerWidth,
                    r:[r.left,r.top,r.right,r.bottom]}}""")
                if any(x != "x" for x in res["hits"]) or not res["on"]:
                    snap_page(page, "24-newform-close-281")
                    fail(f"#281 new issue X hidden ({tag}): {res}")
                page.click("#newclose", timeout=5000)
                if not page.is_hidden("#newmodal"):
                    fail(f"#281 X did not close the form ({tag})")
                ctx.close()

def p0_mode(browser):
    """#384: P0 button after Stop all. Tap: pick mode (red bar with
    the prompt and Cancel). A tapped card darkens at once, does not
    open, and the button reads "P0: #2" while the request is held
    (#145); a server error undoes it. A real pick writes STATE/P0 and
    queues a p0 item that the REAL tools/secretary (P0_SEC) hands out
    first; the red bar shows, the sticky title height includes it,
    and a reload keeps it. End asks first, then clears it. The issue
    page has no Focus button any more."""
    import subprocess
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                              locale="en-US", timezone_id="America/Chicago")
    page = ctx.new_page()
    page.on("pageerror", lambda e: errors.append(f"384: {e}"))
    page.goto(base + "/")
    K, R = "#stopbar #p0b", "#p0bar"
    C = "#list li:not(.grp):has-text('needs you')"  # #2
    page.wait_for_selector(K)
    if page.inner_text(K) != "P0" or page.is_visible(R):
        fail("#384 start: %r, bar shown %r" % (page.inner_text(K), page.is_visible(R)))
    if page.locator("#stopbar button").first.get_attribute("id") == "p0b":
        fail("#384 Stop all is no longer the first stop-bar button")
    if page.eval_on_selector(K, "e=>e.getBoundingClientRect().height") < 44:
        fail("#384 P0 button under 44 px")
    page.click(K)
    page.wait_for_selector(R + ":has-text('Tap the card to make P0')")
    snap_page(page, "25a-p0-pick-384")
    page.click(R + " button")  # Cancel
    page.wait_for_selector(R, state="hidden")
    if page.inner_text(K) != "P0":
        fail("#384 Cancel left the button as %r" % page.inner_text(K))
    held = []
    page.route("**/api/p0", lambda r: held.append(r)
               if r.request.method == "POST" else r.continue_())
    page.click(K)
    page.click(C)
    dk = page.eval_on_selector(C, "e=>[e.classList.contains('p0dark'),"
                               "getComputedStyle(e).filter]")
    if not dk[0] or "brightness" not in dk[1]:
        fail("#384 picked card not darkened: %r" % (dk,))
    if page.is_visible("#modal"):
        fail("#384 a pick opened the card")
    if page.inner_text(K) != "P0: #2" or "All hands: #2" not in page.inner_text(R):
        fail("#384 pick not shown at once: %r" % page.inner_text(K))
    for _ in range(50):
        if held:
            break
        page.wait_for_timeout(100)
    if not held:
        fail("#384 p0 request not sent")
        ctx.close(); return
    held[0].fulfill(status=502, json={"error": "boom"})
    page.wait_for_selector("#ftoast:has-text('P0 failed (boom)')")
    if page.inner_text(K) != "P0" or page.is_visible(R):
        fail("#384 failed pick not undone")
    page.unroute("**/api/p0")
    page.click(K)
    page.click(C)  # now the real server, fake gh, real secretary
    page.wait_for_selector("#ftoast:has-text('#2 is P0: all hands on it')")
    snap_page(page, "25b-p0-on-384")
    try:
        rec = json.load(open(os.path.join(os.environ["STATE_DIR"], "P0")))
    except (OSError, ValueError) as e:
        rec = {"error": str(e)}
    if rec.get("card") != 2:
        fail("#384 STATE/P0 not card 2: %r" % rec)
    nx = subprocess.run([os.environ["P0_SEC"], "next"], capture_output=True,
                        text=True, timeout=30).stdout
    if not re.match(r"ITEM \d+ \(1 more waiting\): P0 \S+ p0 -- P0 \S*#2: all hands", nx):
        fail("#384 p0 item not first in the secretary queue: %r" % nx[:200])
    hh = page.evaluate("[document.querySelector('body.list h1').offsetHeight,"
                       "getComputedStyle(document.body).getPropertyValue('--hh').trim()]")
    if hh[1] != "%dpx" % hh[0]:
        fail("#384 --hh %r is not the title height with the bar %r" % (hh[1], hh[0]))
    if page.evaluate("document.documentElement.scrollWidth") > PHONE_W:
        fail("#384 page wider than the phone with the red bar")
    page.reload()
    page.wait_for_selector(R + ":has-text('All hands: #2')")
    page.wait_for_selector(K + ":has-text('P0: #2')")
    seen = []
    page.once("dialog", lambda d: (seen.append(d.message), d.accept()))
    page.click(K)
    page.wait_for_selector("#ftoast:has-text('P0 ended')")
    if not seen or "End P0 #2" not in seen[0]:
        fail("#384 end did not ask first: %r" % seen)
    if os.path.exists(os.path.join(os.environ["STATE_DIR"], "P0")):
        fail("#384 STATE/P0 left after End")
    if page.inner_text(K) != "P0" or page.is_visible(R):
        fail("#384 end not shown: %r" % page.inner_text(K))
    page.click(C)
    page.wait_for_selector("#mp:has-text('P')")
    if page.locator(".focb, #mfoc").count():
        fail("#384 Focus button still on the issue page")
    ctx.close()

CI_FONT_WIDTH = 435.7  # #1033: CI log, run 50047093160 (Liberation Sans)
PROBE = "The quick brown fox jumps over the lazy dog 0123456789"
PROBE_JS = """(t) => { const s = document.createElement('span');
  s.style.cssText = 'position:absolute;white-space:nowrap;font:17px sans-serif';
  s.textContent = t; s.id = 'fontprobe'; document.body.appendChild(s);
  return s.getBoundingClientRect().width; }"""


def font_verdict(width, local):
    """#1033: (line, is_fail) for the probe width. Every CI layout check
    is calibrated to CI's font, so the local check must draw the same
    width; a mismatch is a FAIL there. In CI it only warns (a runner
    font change must not block every merge): update CI_FONT_WIDTH."""
    if abs(width - CI_FONT_WIDTH) <= 0.5:
        return "font: probe width matches CI (%.1f)" % width, False
    if local:
        return ("#1033 font: local probe width %.1f, CI draws %.1f: text "
                "wraps differently, layout results are not CI's (see "
                "run-in-browser-image.sh)" % (width, CI_FONT_WIDTH)), True
    return ("font: WARN CI probe width %.1f, pinned %.1f: the runner font "
            "changed; update CI_FONT_WIDTH" % (width, CI_FONT_WIDTH)), False


def report_font(browser):
    """#1033: print the font Chrome really draws the app in (CDP
    platform font) and the probe width, in the app page (its lang="en"
    picks another face than a blank page)."""
    ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                              locale="en-US")
    pg = ctx.new_page()
    try:
        pg.goto(base + "/")
        width = pg.evaluate(PROBE_JS, PROBE)
        family = "?"
        try:
            cdp = ctx.new_cdp_session(pg)
            cdp.send("DOM.enable"); cdp.send("CSS.enable")
            root = cdp.send("DOM.getDocument")["root"]["nodeId"]
            nid = cdp.send("DOM.querySelector", {"nodeId": root,
                                                 "selector": "#fontprobe"})["nodeId"]
            fonts = cdp.send("CSS.getPlatformFontsForNode", {"nodeId": nid})["fonts"]
            family = ", ".join(f["familyName"] for f in fonts) or "?"
        except Exception as e:  # the name is a hint; the width decides
            family = "? (%s)" % str(e).splitlines()[0][:80]
        print("font: app sans-serif drawn in %s, probe width 17px %.1f (CI %.1f)"
              % (family, width, CI_FONT_WIDTH), flush=True)
        line, bad = font_verdict(width, bool(os.environ.get("PW_CDP_URL")))
        if bad:
            fail(line)
        else:
            print(line, flush=True)
    except Exception as e:
        fail("#1033 font: probe failed: %s" % str(e).splitlines()[0])
    finally:
        ctx.close()


with sync_playwright() as p:
    # #670: PW_CDP_URL = a Chromium already running (the #187 browser
    # image, tools/check-comms-app-browser); CI launches Chrome itself.
    browser = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"])
               if os.environ.get("PW_CDP_URL")
               else p.chromium.launch(channel="chrome"))
    # #956: the status details are folded by default; the older checks
    # click Stop all, P0 and the alarm chip, so their contexts start
    # with them open. status_row() asks for plain=True (the real default).
    _nc = browser.new_context
    def _ctx(plain=False, **kw):
        c = _nc(**kw)
        if not plain:
            c.add_init_script("try{if(localStorage.getItem('sopen')===null)localStorage.setItem('sopen','1')}catch(e){}")
        return c
    browser.new_context = _ctx
    _new_context = browser.new_context
    def _ctx_with_timeout(*a, **k):  # #951: every context gets the timeout
        c = _new_context(*a, **k); c.set_default_timeout(SHOT_TIMEOUT_MS); return c
    browser.new_context = _ctx_with_timeout
    report_font(browser)  # #1033: first line of the log
    for mode in ("light", "dark"):
        ctx = browser.new_context(viewport={"width": PHONE_W, "height": PHONE_H},
                                  color_scheme=mode, locale="en-US",
                                  timezone_id="America/Chicago")
        ctx.add_init_script(f"localStorage.setItem('mode','{mode}')")
        page = ctx.new_page()
        page.on("pageerror", lambda e, m=mode: errors.append(f"{m}: {e}"))
        watch_issue_requests(page)  # #378: route_issue reuses the query
        try:
            shots(page, mode)
        except Exception as e:  # a stuck step ends this mode only
            fail(f"{mode}: stopped: {str(e)[:400]}")
        ctx.close()
    try:
        live_input(browser)
    except Exception as e:
        fail(f"#187: stopped: {str(e)[:400]}")
    try:
        scrolled_refresh(browser)
    except Exception as e:
        fail(f"#196: stopped: {str(e)[:400]}")
    try:
        scrolled_refresh_new_data(browser)
    except Exception as e:
        fail(f"#196b: stopped: {str(e)[:400]}")
    try:
        oldest_unread(browser)
    except Exception as e:
        fail(f"#257: stopped: {str(e)[:400]}")
    try:
        newform_close(browser)
    except Exception as e:
        fail(f"#269: stopped: {str(e)[:400]}")
    try:
        newform_close_matrix(browser)
    except Exception as e:
        fail(f"#281: stopped: {str(e)[:400]}")
    try:
        p0_mode(browser)
    except Exception as e:
        fail(f"#384: stopped: {str(e)[:400]}")
    try:
        chat_pictures(browser)
    except Exception as e:
        fail(f"#509: stopped: {str(e)[:400]}")
    try:  # #1120 (#243 phase 5): the plan's 390 px phone
        chat_pictures(browser, 390, "-390")
    except Exception as e:
        fail(f"#1120: stopped: {str(e)[:400]}")
    try:
        search_hides_sched(browser)
        sched_box_scroll(browser)
    except Exception as e:
        fail(f"#908: stopped: {str(e)[:400]}")
    try:
        sched_job_toggle(browser)
    except Exception as e:
        fail(f"#2867: stopped: {str(e)[:400]}")
    try:
        status_row(browser)
    except Exception as e:
        fail(f"#956: stopped: {str(e)[:400]}")
    try:
        file_attach(browser)
    except Exception as e:
        fail(f"#774: stopped: {str(e)[:400]}")
    try:
        claude_card(browser)
    except Exception as e:
        fail(f"#387: stopped: {str(e)[:400]}")
    try:
        header_taps(browser)
    except Exception as e:
        fail(f"#3978: stopped: {str(e)[:400]}")
    try:
        idle_worker(browser)
    except Exception as e:
        fail(f"#463: stopped: {str(e)[:400]}")
    try:
        now_count(browser)
    except Exception as e:
        fail(f"#643: stopped: {str(e)[:400]}")
    try:
        calendar_rows(browser)
    except Exception as e:
        fail(f"#513: stopped: {str(e)[:400]}")
    try:
        calendar_grids(browser)
    except Exception as e:
        fail(f"#518: stopped: {str(e)[:400]}")
    try:
        needs_groups(browser)
    except Exception as e:
        fail(f"#582: stopped: {str(e)[:400]}")
    try:
        page_scripts_load(browser)
    except Exception as e:
        fail(f"#1128: stopped: {str(e)[:400]}")
    try:
        network_drop(browser)
        list_error_reply(browser)
    except Exception as e:
        fail(f"#679: stopped: {str(e)[:400]}")
    browser.close()

with open(os.path.join(out, "errors.txt"), "w") as f:
    f.write("\n".join(errors) + "\n")
print(f"{len(os.listdir(out)) - 1} screenshots, {len(errors)} page errors")
print(f"{len(fails)} failed check(s)" + "".join("\n  " + m for m in fails))
sys.exit(1 if errors or fails else 0)
