"""Stub playwright for tests/test_run_app_flow_live_session.sh (#3924).
STUB_FAIL=1: the page raises on goto. STUB_BAD_JPEG=1: screenshot
returns text, so write_frame raises."""
import os


class Page:
    mouse = type("M", (), {"click": staticmethod(lambda x, y: None)})()

    def goto(self, url):
        if os.environ.get("STUB_FAIL"):
            raise KeyboardInterrupt("stub crash")

    def screenshot(self, path=None, type="png"):
        data = "text" if os.environ.get("STUB_BAD_JPEG") else b"\xff\xd8JPEG"
        if path:
            open(path, "wb").write(b"PNG")
        return data


class Ctx:
    def new_page(self):
        return Page()


class Br:
    def new_context(self, **k):
        return Ctx()


class Chromium:
    def launch(self, **k):
        return Br()


class _P:
    chromium = Chromium()

    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False


def sync_playwright():
    return _P()
