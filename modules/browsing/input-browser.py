#!/usr/bin/python3 -I
"""User input for the #187 browser: taps and keys from the phone.

Only the todo app calls this (POST /api/browser-tap, -keys).
Claude drives the browser with control-browser.py, which keeps
the deny list; this entry point has none, because the user
presses Buy (decision 0045). One JSON request on stdin, never
argv (typed text must not show in `ps`):
  {"do": "tap", "addr": IP, "fx": 0..1, "fy": 0..1, "url": U}
  {"do": "keys", "addr": IP, "text": T}  or  "key": Enter|Tab|Backspace
Rules (wiki/plans/online-browsing.md, login view input):
- addr must be a non-loopback address (the phone's VPN
  address the app saw); else refused and logged.
- tap: fx/fy are fractions of the frame the user saw;
  mapped with the frame's own size from live.json. "url" is
  the URL shown with that frame; a different page now -> 4.
- keys: typed text is never logged or echoed, only its
  length. At most 500 characters.
Exit 0 ok, 2 bad request, 3 refused, 4 page changed (look
again). Errors never contain the typed text.
"""
import importlib.util
import ipaddress
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
LIVE = os.environ.get("BROWSER_LIVE_DIR") or os.path.expanduser(
    "~/.local/state/claude-setup/browser/live")
TEXT_MAX = 500
KEYS = {"Enter": 13, "Tab": 9, "Backspace": 8}


def _cb():
    spec = importlib.util.spec_from_file_location(
        "control_browser", os.path.join(HERE, "control-browser.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


cb = _cb()


def remote(addr):
    """True for a real client address (not loopback, not empty)."""
    try:
        ip = ipaddress.ip_address(str(addr))
    except ValueError:
        return False
    if ip.version == 6 and ip.ipv4_mapped:
        ip = ip.ipv4_mapped
    return not (ip.is_loopback or ip.is_unspecified)


def frame_size(live=None):
    """(width, height, offsetTop) of the newest frame in CSS px."""
    with open(os.path.join(live or LIVE, "live.json"),
              encoding="utf-8") as f:
        m = json.load(f)
    w, h = float(m["deviceWidth"]), float(m["deviceHeight"])
    if w <= 0 or h <= 0:
        raise ValueError("no frame size")
    return w, h, float(m.get("offsetTop", 0))


def frac(v):
    if isinstance(v, bool) or not isinstance(v, (int, float)):
        raise ValueError("fx/fy must be numbers")
    if not 0 <= v <= 1:
        raise ValueError("fx/fy out of range")
    return float(v)


LABEL_JS = ("(e => e ? ((e.innerText || e.value || e.alt || '')"
            " + ' ' + (e.getAttribute('aria-label') || '')).trim()"
            ".slice(0, 80) : '')(document.elementFromPoint({x}, {y}))")
FIELD_JS = ("(e => e ? (e.type || e.tagName) : '')"
            "(document.activeElement)")


def tap(page, req, entry, live=None):
    fx, fy = frac(req.get("fx")), frac(req.get("fy"))
    w, h, top = frame_size(live)
    now = page.url()
    entry["url"] = now
    if req.get("url") != now:
        return 4, "page changed; look again"
    x, y = round(fx * w), round(fy * h - top)
    if y < 0:
        return 2, "tap above the page"
    entry.update(x=x, y=y)
    entry["label"] = page.js(LABEL_JS.format(x=x, y=y)) or ""
    for kind in ("mousePressed", "mouseReleased"):
        page.call("Input.dispatchMouseEvent", type=kind, x=x, y=y,
                  button="left", clickCount=1)
    return 0, "ok"


def keys(page, req, entry):
    entry["url"] = page.url()
    entry["field"] = str(page.js(FIELD_JS) or "")[:20]
    if "key" in req:
        name = req["key"]
        if name not in KEYS:
            return 2, "unknown key"
        entry["key"] = name
        for kind in ("keyDown", "keyUp"):
            page.call("Input.dispatchKeyEvent", type=kind, key=name,
                      code=name, windowsVirtualKeyCode=KEYS[name])
        return 0, "ok"
    text = req.get("text")
    if not isinstance(text, str) or not text:
        return 2, "no text"
    if len(text) > TEXT_MAX:
        return 2, "text too long"
    entry["chars"] = len(text)  # never the text itself
    page.call("Input.insertText", text=text)
    return 0, "ok"


def handle(req, page_fn=None, logf=None, live=None):
    """Run one request; returns (exit code, message)."""
    page_fn = page_fn or cb.Page
    if not isinstance(req, dict) or req.get("do") not in ("tap", "keys"):
        return 2, "bad request"
    addr = str(req.get("addr", ""))[:64]
    entry = {"action": "user-" + req["do"], "actor": "user",
             "addr": addr}
    if not remote(addr):
        cb.log(dict(entry, result="refused", why="no remote address"),
               logf)
        return 3, "refused: only the app, from the phone"
    try:
        page = page_fn()
        if req["do"] == "tap":
            rc, msg = tap(page, req, entry, live)
        else:
            rc, msg = keys(page, req, entry)
    except (RuntimeError, OSError, ValueError, KeyError, ImportError,
            TimeoutError) as e:
        # Messages from our own checks only; the text is not in them.
        msg = str(e) if isinstance(e, ValueError) else type(e).__name__
        cb.log(dict(entry, result="error", why=msg[:120]), logf)
        return 2, "error: " + msg[:120]
    cb.log(dict(entry, result={0: "ok", 4: "stale"}.get(rc, "bad"),
                why=None if rc == 0 else msg), logf)
    return rc, msg


def main():
    try:
        req = json.loads(sys.stdin.read(4096))
    except ValueError:
        print("bad request", file=sys.stderr)
        return 2
    rc, msg = handle(req)
    print(msg, file=sys.stderr if rc else sys.stdout)
    return rc


if __name__ == "__main__":
    sys.exit(main())
