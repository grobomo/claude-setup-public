"""Shared fixture for pain tests on the hub stub (#1794): a stub on a temp socket with a fake clock."""
import os, shutil, socket, subprocess, sys, tempfile, threading, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
STUB = os.path.join(ROOT, "modules", "hub", "stub", "hub-stub.py")
PAIN = os.path.join(ROOT, "modules", "pain")
sys.path.insert(0, os.path.join(ROOT, "tests", "harness"))
sys.path.insert(0, PAIN)
import hubclient  # noqa: E402


class StubCase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.sock = os.path.join(self.tmp, "hub.sock")
        # #3091: verify.check writes master-log lines; keep them in the temp dir
        self._ml_env = {k: os.environ.get(k) for k in ("MASTER_LOG_DIR", "MASTER_LOG_JOURNAL")}
        os.environ["MASTER_LOG_DIR"] = os.path.join(self.tmp, "master-log")
        os.environ["MASTER_LOG_JOURNAL"] = "0"
        env = {k: v for k, v in os.environ.items() if k != "HUB_CLOCK_FILE"}
        self.stub = subprocess.Popen([sys.executable, "-I", STUB, "--socket", self.sock, "--test-mode"], env=env)
        for _ in range(100):
            s = socket.socket(socket.AF_UNIX)
            try:
                s.connect(self.sock)
                break
            except OSError:
                threading.Event().wait(0.1)
            finally:
                s.close()

    def tearDown(self):
        self.stub.kill()
        self.stub.wait()
        for k, v in self._ml_env.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
        shutil.rmtree(self.tmp, ignore_errors=True)

    def call(self, method, path, body=None):
        return hubclient.call(self.sock, method, path, body, token="pain.responder")

    def advance(self, s):
        self.call("POST", "/_test/advance", {"seconds": s})

    def cases(self):
        return self.call("GET", "/cases")[1]["cases"]
