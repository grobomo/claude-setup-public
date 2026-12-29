"""pw_driver live frames (#3928): switch, session folder, failure safety."""
import os, shutil, sys, tempfile, unittest, json
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import pw_driver


class Page:
    url = "http://x/"
    def __init__(self, boom=False): self.boom = boom
    def goto(self, u): pass
    def screenshot(self, type=None):
        if self.boom:
            raise RuntimeError("shot")
        return b"\xff\xd8JPEG"


class Ctx:
    def __init__(self, page): self.page = page
    def route(self, *a): pass
    def route_web_socket(self, *a): pass
    def on(self, *a): pass
    def new_page(self): return self.page
    def close(self): pass


class Browser:
    def __init__(self, page): self.page = page
    def new_context(self, **k): return Ctx(self.page)
    def close(self): pass


class PW:
    def __init__(self, page):
        self.chromium = self; self.page = page
    def launch(self, **k): return Browser(self.page)


class T(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.saved = dict(os.environ)
        self.addCleanup(self._restore)
        os.environ["LIVE_SESSIONS_DIR"] = os.path.join(self.tmp, "s")
        os.environ.pop("CONSOLE_RUNNER_LIVE", None)

    def _restore(self):
        os.environ.clear(); os.environ.update(self.saved)

    def drv(self, page=None):
        return pw_driver.PlaywrightDriver([".*"], pw=PW(page or Page()))

    def folders(self):
        d = os.environ["LIVE_SESSIONS_DIR"]
        return os.listdir(d) if os.path.isdir(d) else []

    def test_on_writes_frame_and_ends(self):
        os.environ["CONSOLE_RUNNER_LIVE"] = "1"
        d = self.drv()
        d.open("http://x/")
        d.close()
        f = self.folders()
        self.assertEqual(len(f), 1)
        base = os.path.join(os.environ["LIVE_SESSIONS_DIR"], f[0])
        self.assertEqual(open(base + "/live.jpg", "rb").read(), b"\xff\xd8JPEG")
        self.assertTrue(json.load(open(base + "/meta.json"))["ended"])

    def test_off_makes_no_folder(self):
        d = self.drv()
        d.open("http://x/")
        d.close()
        self.assertEqual(self.folders(), [])

    def test_other_value_is_off(self):
        os.environ["CONSOLE_RUNNER_LIVE"] = "0"
        self.drv().close()
        self.assertEqual(self.folders(), [])

    def test_raising_helper_does_not_break(self):
        os.environ["CONSOLE_RUNNER_LIVE"] = "1"
        d = self.drv(Page(boom=True))
        d.open("http://x/")  # screenshot raises: swallowed
        d.close()
        # start itself failing (sessions root is a file)
        open(os.path.join(self.tmp, "f"), "w").close()
        os.environ["LIVE_SESSIONS_DIR"] = os.path.join(self.tmp, "f", "x")
        d = self.drv()
        d.open("http://x/")
        d.close()


if __name__ == "__main__":
    unittest.main()
