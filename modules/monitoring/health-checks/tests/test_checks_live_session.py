"""#3929: both screenshot checks write live frames (stub browser)."""
import glob, importlib.util, json, os, shutil, sys, tempfile, types, unittest

D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "checks")
JPG = b"\xff\xd8stub\xff\xd9"


def load(name):
    spec = importlib.util.spec_from_file_location(
        name.replace("-", "_"), os.path.join(D, name + ".py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


class Boom:
    def write_frame(self, j): raise RuntimeError("x")
    def end(self): raise RuntimeError("x")


class FakePage:  # playwright page
    def __init__(self, fail=False): self.fail = fail
    def goto(self, *a, **k):
        if self.fail: raise RuntimeError("boom")
    def wait_for_load_state(self, *a, **k): pass
    def screenshot(self, path=None, type=None):
        if path:
            open(path, "wb").write(b"png")
        return JPG


class Cdp:  # control-browser Page
    def __init__(self, fail=False): self.fail = fail
    def call(self, m, **k):
        if self.fail and m == "Page.navigate": raise RuntimeError("boom")
        import base64
        return {"data": base64.b64encode(JPG).decode()}
    def js(self, e): return False


class T(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        self.s = os.path.join(self.t, "sess")
        self.o = os.path.join(self.t, "out"); os.mkdir(self.o)
        os.environ["LIVE_SESSIONS_DIR"] = self.s
        os.environ["SETTLE"] = "0"
        sys.modules["playwright"] = types.ModuleType("playwright")
        sa = types.ModuleType("playwright.sync_api")
        self.fail = False
        outer = self

        class B:
            def new_page(s, **k): return FakePage(outer.fail)
            def close(s): pass

        class Ctx:
            chromium = types.SimpleNamespace(launch=lambda **k: B())
            def __enter__(s): return s
            def __exit__(s, *a): return False
        sa.sync_playwright = lambda: Ctx()
        sys.modules["playwright.sync_api"] = sa

    def run_check(self, which, fail=False, boom=False):
        self.fail = fail
        m = load(which)
        if boom:
            m._live_start = lambda: Boom()
        if which == "take-app-page-shots":
            return m.main(["x", "http://h", self.o])
        return m.main(["x", "http://h", self.o],
                      page_fn=lambda: Cdp(fail),
                      start=lambda p: None)

    def folders(self):
        return glob.glob(os.path.join(self.s, "*"))

    def check_ok(self, which):
        self.assertEqual(self.run_check(which), 0)
        f = self.folders(); self.assertEqual(len(f), 1)
        self.assertTrue(json.load(open(f[0] + "/meta.json"))["ended"])
        self.assertEqual(open(f[0] + "/live.jpg", "rb").read(), JPG)

    def check_fail(self, which):
        self.assertEqual(self.run_check(which, fail=True), 2)
        f = self.folders(); self.assertEqual(len(f), 1)
        self.assertTrue(json.load(open(f[0] + "/meta.json"))["ended"])

    def check_boom(self, which):
        self.assertEqual(self.run_check(which, boom=True), 0)

    def test_playwright_ok(self): self.check_ok("take-app-page-shots")
    def test_cdp_ok(self): self.check_ok("capture-pages-over-cdp")
    def test_playwright_raise(self): self.check_fail("take-app-page-shots")
    def test_cdp_raise(self): self.check_fail("capture-pages-over-cdp")
    def test_playwright_helper_raises(self):
        self.check_boom("take-app-page-shots")
    def test_cdp_helper_raises(self): self.check_boom("capture-pages-over-cdp")


if __name__ == "__main__":
    unittest.main()
