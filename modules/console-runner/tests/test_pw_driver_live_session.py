"""pw_driver live frames (#3928): switch, session folder, failure safety."""
import os, shutil, sys, tempfile, unittest, json
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import pw_driver


class Page:
    url = "http://x/"
    def __init__(self, boom=False): self.boom = boom
    def goto(self, u): pass
    def screenshot(self, type=None, mask=None):
        self.shots = getattr(self, "shots", []) + [mask]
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
        self.assertEqual(sorted(os.listdir(base)), ["meta.json"])
        self.assertFalse(os.path.exists(base + "/live.jpg"))
        self.assertTrue(json.load(open(base + "/meta.json"))["ended"])

    def test_frame_exists_before_close(self):
        os.environ["CONSOLE_RUNNER_LIVE"] = "1"
        d = self.drv()
        d.open("http://x/")
        base = os.path.join(os.environ["LIVE_SESSIONS_DIR"], self.folders()[0])
        self.assertEqual(open(base + "/live.jpg", "rb").read(), b"\xff\xd8JPEG")
        d.close()

    def test_atexit_hook_deletes_frame(self):
        os.environ["CONSOLE_RUNNER_LIVE"] = "1"
        d = self.drv()
        d.open("http://x/")  # never closed
        base = os.path.join(os.environ["LIVE_SESSIONS_DIR"], self.folders()[0])
        pw_driver._live_drop(d._live)
        self.assertFalse(os.path.exists(base + "/live.jpg"))
        self.assertTrue(os.path.exists(base + "/meta.json"))

    def _type(self, field, typ):
        os.environ["CONSOLE_RUNNER_LIVE"] = "1"
        os.environ["LIVE_SESSIONS_DIR"] = tempfile.mkdtemp(dir=self.tmp)
        page = Page()
        class Loc:
            def count(s): return 1
            def fill(s, v): pass
            def get_attribute(s, a): return typ
        page.locator = lambda sel: Loc()
        d = self.drv(page)
        d.open("http://x/")
        base = os.path.join(os.environ["LIVE_SESSIONS_DIR"], self.folders()[0])
        os.unlink(base + "/live.jpg")
        d.type_into(field, "v")
        return os.path.exists(base + "/live.jpg")

    def test_type_plain_field_takes_frame(self):
        self.assertTrue(self._type("username", "text"))

    def test_type_password_type_takes_no_frame(self):
        self.assertFalse(self._type("pw1", "PassWord"))

    def test_type_secret_names_take_no_frame(self):
        for n in ("api_TOKEN", "apiKey", "client-Secret", "Password"):
            self.assertFalse(self._type(n, "text"), n)

    def test_type_unreadable_type_fails_closed(self):
        def boom(a): raise RuntimeError("x")
        os.environ["CONSOLE_RUNNER_LIVE"] = "1"
        class Loc:
            get_attribute = staticmethod(boom)
        self.assertTrue(pw_driver._is_secret_field(Loc(), "user"))

    def _masked_driver(self, boom_on_mask=False):
        os.environ["CONSOLE_RUNNER_LIVE"] = "1"
        page = Page()
        class Loc:
            def __init__(s, sel): s.sel = sel
            def count(s): return 1
            def fill(s, v): pass
            def get_attribute(s, a): return "password"
        page.locator = Loc
        if boom_on_mask:
            real = page.screenshot
            def shot(type=None, mask=None):
                if mask:
                    raise RuntimeError("mask")
                return real(type=type)
            page.screenshot = shot
        d = self.drv(page)
        d.open("http://x/")
        base = os.path.join(os.environ["LIVE_SESSIONS_DIR"], self.folders()[0])
        return d, page, base

    def test_frames_mask_secret_field_after_typing(self):
        d, page, base = self._masked_driver()
        self.assertEqual(page.shots, [None])  # nothing typed yet
        d.type_into("pw1", "hunter2")
        d._frame()
        sels = [l.sel for l in page.shots[-1]]
        self.assertEqual(sels, ['input[name="pw1"]'])

    def test_masked_shot_failure_writes_no_frame(self):
        d, page, base = self._masked_driver(boom_on_mask=True)
        d.type_into("pw1", "hunter2")
        os.unlink(base + "/live.jpg")
        d._frame()  # raises inside: no frame, no retry unmasked
        self.assertFalse(os.path.exists(base + "/live.jpg"))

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
