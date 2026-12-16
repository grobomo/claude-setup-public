"""Make every page.route handler survive "Route is already handled!" (#378).

A handler that waits (route.fetch(), or a held route fulfilled later)
can lose the race against page.unroute() or a reload: Playwright then
raises "Route is already handled!" from route.fulfill(), and the whole
screenshot run stops (rare CI flake: run 49291787379, PR 139; again
run 49843365124, PR 589). The route is dead anyway (the page moved
on), so the error is harmless; only this exact error is swallowed and
logged as a NOTE. Any other error still propagates.

install(Page) patches Page.route / Page.unroute once, so every page
(and every future page.route call) is covered with no call-site change.
unroute(glob, handler) still works with the original handler.
"""
import functools

MSG = "Route is already handled"
_PATCHED = "_safe_route_patched"


def wrap(handler):
    """Return handler that swallows only the already-handled error."""
    @functools.wraps(handler)
    def safe(route, *a):
        try:
            return handler(route, *a)
        except Exception as e:  # playwright Error has no stable base here
            if MSG not in str(e):
                raise
            print("NOTE #378: late route ignored (%s)"
                  % getattr(getattr(route, "request", None), "url", "?"),
                  flush=True)
    return safe


def install(page_cls):
    """Patch page_cls.route and .unroute (idempotent)."""
    if getattr(page_cls, _PATCHED, False):
        return
    route, unroute = page_cls.route, page_cls.unroute

    def new_route(self, url, handler, **kw):
        safe = wrap(handler)
        self.__dict__.setdefault("_safe_handlers", []).append(
            (handler, safe))
        return route(self, url, safe, **kw)

    def new_unroute(self, url, handler=None):
        if handler is not None:
            for h, s in self.__dict__.get("_safe_handlers", []):
                if h is handler:
                    handler = s
                    break
        return unroute(self, url, handler)
    page_cls.route, page_cls.unroute = new_route, new_unroute
    setattr(page_cls, _PATCHED, True)
