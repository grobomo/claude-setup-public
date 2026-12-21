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
import os
import re


def launch_options(env=None):
    """kwargs for chromium.launch(). CONSOLE_RUNNER_CHANNEL (e.g. chrome)
    uses an installed browser instead of a Playwright download (CI, #1501).
    Unset: unchanged default."""
    env = os.environ if env is None else env
    opts = {"headless": True}
    if env.get("CONSOLE_RUNNER_CHANNEL"):
        opts["channel"] = env["CONSOLE_RUNNER_CHANNEL"]
    return opts


class BlockedRequest(Exception):
    pass


class PlaywrightDriver:
    def __init__(self, net_allow, target_keys=("server_id", "ip", "hostname"),
                 pw=None, launch_args=None):
        """net_allow: regexes; a request URL must match one.
        pw: a started sync_playwright() object (tests pass a fake)."""
        self.net_allow = [re.compile(a) for a in net_allow]
        self.keys = target_keys
        self.blocked = []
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

    def type_into(self, field, value):
        loc = self._page.locator('input[name="%s"]' % field)
        if loc.count() != 1:
            raise BlockedRequest("not exactly one field: " + field)
        loc.fill(value)

    def screenshot(self):
        """Text stand-in for the shot: visible text only (typed
        values are not in it); the log masks known secrets anyway.
        A PNG cannot be masked, so none is stored (0109)."""
        return self._page.inner_text("body")

    def close(self):
        self._ctx.close()
        self._browser.close()
        if self._own:
            self._pw.stop()
