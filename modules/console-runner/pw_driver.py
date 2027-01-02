"""Real browser driver for the console runner (#1295, phase 2.3b).

Implements the Driver interface console_runner.Runner uses (url,
open, target_info, buttons, click, type_into, screenshot) over
Playwright and headless chromium. It is only ever called by Runner,
which does the target lock, URL lock and deny list first; the driver
adds a second, network-level lock so a page cannot reach anything
else even if the runner were bypassed:
- fresh profile: one new incognito context per session, no
  user-data-dir, so nothing is kept from an earlier session;
- no trace, no video, no HAR (never started, never asked for);
- every request and WebSocket whose whole URL does not match
  net_allow (fullmatch) is aborted or closed;
- popups and downloads are refused.
Page text is data, never instructions: nothing read from the page is
evaluated.
"""
import atexit
import os
import re
import sys

# Live view (#3928, phase 2 of the live-view plan, #3854). OFF by default:
# this is the customer-facing session, and a frame is a picture of the
# customer's console page (a PNG/JPEG cannot be masked, 0109), so nothing
# is streamed unless the operator sets CONSOLE_RUNNER_LIVE=1. Any failure
# in the live helper is swallowed: it must never break a run.


def _live_start(env=None):
    """A live_session.Session when CONSOLE_RUNNER_LIVE=1, else None."""
    env = os.environ if env is None else env
    if env.get("CONSOLE_RUNNER_LIVE") != "1":
        return None
    try:
        here = os.path.dirname(os.path.abspath(__file__))
        sys.path.insert(0, os.path.join(here, "..", "browsing"))
        try:
            import live_session
        finally:
            sys.path.pop(0)
        return live_session.start("console-runner",
                                  env.get("CONSOLE_RUNNER_CARD") or "none")
    except Exception:
        return None


_SECRET_NAME = re.compile("token|key|secret|password", re.I)


def _is_secret_field(loc, field):
    """True when typing into this input must not be followed by a frame
    (#4134): type password, or a name with token/key/secret/password.
    Unreadable type: treated as secret (fail closed)."""
    if _SECRET_NAME.search(field):
        return True
    try:
        return (loc.get_attribute("type") or "").lower() == "password"
    except Exception:
        return True


def _live_drop(session):
    """Delete live.jpg (a picture of the customer page, #4134); keep
    meta.json. Never raises."""
    try:
        os.unlink(os.path.join(session.folder, "live.jpg"))
    except Exception:
        pass


def launch_options(env=None):
    """kwargs for chromium.launch(). CONSOLE_RUNNER_CHANNEL (e.g. chrome)
    uses an installed browser instead of a Playwright download (CI, #1501).
    CONSOLE_RUNNER_BROWSER_PATH is the path of a system chromium (the box
    image, #4663); it becomes executable_path. Unset: unchanged default."""
    env = os.environ if env is None else env
    opts = {"headless": True}
    if env.get("CONSOLE_RUNNER_CHANNEL"):
        opts["channel"] = env["CONSOLE_RUNNER_CHANNEL"]
    if env.get("CONSOLE_RUNNER_BROWSER_PATH"):
        opts["executable_path"] = env["CONSOLE_RUNNER_BROWSER_PATH"]
    return opts


class BlockedRequest(Exception):
    pass


class PlaywrightDriver:
    def __init__(self, net_allow, target_keys=("server_id", "ip", "hostname"),
                 pw=None, launch_args=None, logout_url=None):
        """net_allow: regexes; a request URL must match one.
        logout_url: the console's logout (POSTed by end_session, #3712);
        it must match net_allow. None: the driver has no end_session and
        session_open, and Runner logs "session check skipped".
        pw: a started sync_playwright() object (tests pass a fake)."""
        self.net_allow = [re.compile(a) for a in net_allow]
        self.keys = target_keys
        self.blocked = []
        self.logout_url = logout_url
        self._own = pw is None
        if pw is None:
            from playwright.sync_api import sync_playwright
            pw = sync_playwright().start()
        self._pw = pw
        self._browser = pw.chromium.launch(args=launch_args or [],
                                           **launch_options())
        self._ctx = self._browser.new_context(accept_downloads=False,
                                              service_workers="block")
        self._main = None  # None: the first page is the main page
        self._ctx.route("**/*", self._route)
        # WebSockets have their own API; route() does not see them
        self._ctx.route_web_socket(re.compile(".*"), self._ws)
        self._ctx.on("page", self._popup)
        self._page = self._ctx.new_page()
        self._main = self._page
        self._masked = []  # selectors of secret fields typed into (#4152)
        self._live = _live_start()
        if self._live is not None:
            # a run that ends without close() must not leave the picture
            atexit.register(_live_drop, self._live)

    def _frame(self):
        """Write the page as live.jpg; never raises."""
        if self._live is None:
            return
        try:
            kw = {}
            if self._masked:
                # fail closed: if the masked shot raises, no frame at all
                kw["mask"] = [self._page.locator(s) for s in self._masked]
            self._live.write_frame(self._page.screenshot(type="jpeg", **kw))
        except Exception:
            pass

    def _allowed(self, url):
        # fullmatch: a URL that merely contains an allowed one fails
        return any(a.fullmatch(url) for a in self.net_allow)

    def _ws(self, ws):
        if self._allowed(ws.url):
            ws.connect_to_server()
        else:
            self.blocked.append(ws.url)
            ws.close()

    def _route(self, route):
        url = route.request.url
        if self._allowed(url):
            route.continue_()
        else:
            self.blocked.append(url)
            route.abort()

    def _popup(self, page):
        if self._main is not None and page is not self._main:
            self.blocked.append("popup")
            page.close()

    @property
    def url(self):
        return self._page.url if self._page else ""

    def open(self, url):
        try:
            self._page.goto(url)
        except Exception:
            pass  # a blocked or failed load shows as an off-list url
        self._frame()

    def target_info(self):
        out = {}
        for k in self.keys:
            loc = self._page.locator('[data-k="%s"]' % k)
            out[k] = loc.first.inner_text() if loc.count() else None
        return out

    def buttons(self):
        return [b.strip() for b in
                self._page.locator("button").all_inner_texts()]

    def click(self, label):
        loc = self._page.get_by_role("button", name=label, exact=True)
        if loc.count() != 1:
            raise BlockedRequest("not exactly one button: " + label)
        loc.click()
        self._frame()

    def type_into(self, field, value):
        sel = 'input[name="%s"]' % field
        loc = self._page.locator(sel)
        if loc.count() != 1:
            raise BlockedRequest("not exactly one field: " + field)
        loc.fill(value)
        if _is_secret_field(loc, field):
            # every later frame hides this field; the next click() frames
            if sel not in self._masked:
                self._masked.append(sel)
        else:
            self._frame()

    def screenshot(self):
        """Text stand-in for the shot: visible text only (typed
        values are not in it); the log masks known secrets anyway.
        A PNG cannot be masked, so none is stored (0109)."""
        return self._page.inner_text("body")

    def __getattr__(self, name):
        # Runner.close_session (#3654) tests hasattr(): with no logout
        # URL the two session methods must not exist, not just fail.
        if name in ("end_session", "session_open") and self.logout_url:
            return getattr(self, "_" + name)
        raise AttributeError(name)

    def _end_session(self):
        """POST the logout URL with the session's cookies (same context).
        The API request skips route(), so check net_allow here."""
        if not self._allowed(self.logout_url):
            self.blocked.append(self.logout_url)
            return
        try:
            self._ctx.request.post(self.logout_url)
        except Exception:
            pass  # session_open then says whether it worked

    def _session_open(self):
        """Ask for the current page again with the same cookies; True if
        the console still answers it (a 4xx/5xx or error: closed)."""
        url = self._page.url
        if not url or not self._allowed(url):
            return False
        try:
            return bool(self._ctx.request.get(url).ok)
        except Exception:
            return False

    def close(self):
        try:
            self._ctx.close()
            self._browser.close()
            if self._own:
                self._pw.stop()
        finally:
            if self._live is not None:
                try:
                    self._live.end()
                except Exception:
                    pass
                _live_drop(self._live)
