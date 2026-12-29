#!/usr/bin/python3 -I
"""capture-pages-over-cdp.py URL DIR: one phone-size PNG per app page.

Runs INSIDE the #187 browser image (take-app-page-shots-offline.sh,
#549, decision 0067). Starts its own headless Chromium, sets a
390x844 phone viewport over the DevTools protocol (Page class of
modules/browsing/control-browser.py) and saves DIR/PAGE.png for
each page in PAGES. Last line: "N pages, peak RAM M MB" (the
container's cgroup memory.peak). Exit 0 ok, 2 error.
Env: CHROME (browser binary), SETTLE (s to wait after load, for
the pages' own fetch() calls; default 1.5),
FLOW_WAIT (s between reloads while Flow says loading; default 5).
"""
import base64, importlib.util, os, shutil, subprocess, sys, tempfile, time

PAGES = {"list": "/", "chat": "/chat", "sketch": "/sketch",
         "stats": "/stats", "alerts": "/alerts",
         "activity": "/activity", "schedule": "/schedule"}
CHROME = os.environ.get("CHROME",
                        "/usr/lib64/chromium-browser/headless_shell")
PORT = 9222
# #1734: /stats fills its Flow panel in a background thread, so the
# first load after a restart or cache expiry says "Flow: loading".
# Reload until it is gone (FLOW_WAIT s apart, FLOW_TRIES at most).
LOADING = "document.body.innerText.includes('Flow: loading')"
FLOW_TRIES = 6
LOADED = ("new Promise(r => document.readyState == 'complete'"
          " ? r() : addEventListener('load', () => r()))")


def load_control():
    here = os.path.dirname(os.path.abspath(__file__))
    spec = importlib.util.spec_from_file_location("control", os.path.join(
        here, "..", "..", "..", "browsing", "control-browser.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def start_chrome(profile):
    return subprocess.Popen(
        [CHROME, "--remote-debugging-port=%d" % PORT,
         "--user-data-dir=" + profile, "--no-first-run",
         "about:blank"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def connect(page_fn, tries=30):
    for _ in range(tries - 1):  # Chromium may still be starting
        try:
            return page_fn()
        except OSError:
            time.sleep(1)
    return page_fn()


# #3929: live frames for the live view (modules/browsing/
# live_session.py). Every helper swallows its own errors: a live
# view problem must never change the check result.
def _live_start():
    try:
        import importlib.util
        p = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                         "..", "..", "..", "browsing", "live_session.py")
        spec = importlib.util.spec_from_file_location("live_session", p)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        return mod.start(os.environ.get("LIVE_AGENT", "health-check"),
                         os.environ.get("LIVE_CARD", "app-pages"))
    except Exception:  # noqa: BLE001
        return None


def _live_frame(sess, jpeg):
    try:
        if sess is not None:
            sess.write_frame(jpeg)
    except Exception:  # noqa: BLE001
        pass


def _live_end(sess):
    try:
        if sess is not None:
            sess.end()
    except Exception:  # noqa: BLE001
        pass


def shoot(page, base, out, settle, flow_wait=5.0, live=None):
    page.call("Emulation.setDeviceMetricsOverride", width=390,
              height=844, deviceScaleFactor=1, mobile=True)
    for name, path in PAGES.items():
        page.call("Page.navigate", url=base + path)
        page.js(LOADED)
        time.sleep(settle)
        for _ in range(FLOW_TRIES):
            if not page.js(LOADING):
                break
            time.sleep(flow_wait)
            page.call("Page.navigate", url=base + path)
            page.js(LOADED)
            time.sleep(settle)
        data = page.call("Page.captureScreenshot")["data"]
        with open(os.path.join(out, name + ".png"), "wb") as f:
            f.write(base64.b64decode(data))
        try:
            _live_frame(live, base64.b64decode(page.call(
                "Page.captureScreenshot", format="jpeg")["data"]))
        except Exception:  # noqa: BLE001
            pass
    return len(PAGES)


def peak_mb(path="/sys/fs/cgroup/memory.peak"):
    try:
        with open(path) as f:
            return "%d MB" % (int(f.read()) // 2**20)
    except (OSError, ValueError):
        return "unknown"


def main(argv, page_fn=None, start=start_chrome):
    if len(argv) != 3:
        print(__doc__.splitlines()[0]); return 2
    base, out = argv[1].rstrip("/"), argv[2]
    settle = float(os.environ.get("SETTLE", "1.5"))
    proc = None
    live = _live_start()
    # Chromium profile dir: removed in finally (#1142; it leaked
    # one dir in /tmp per run before).
    profile = tempfile.mkdtemp(prefix="chrome-")
    try:
        if page_fn is None:
            page_fn = load_control().Page
        proc = start(profile)
        n = shoot(connect(page_fn), base, out, settle,
                 float(os.environ.get("FLOW_WAIT", "5")), live)
    except Exception as e:  # noqa: BLE001 -- one line for the card
        msg = (str(e).splitlines() or [type(e).__name__])[0]
        print("screenshot failed: %s" % msg[:120])
        return 2
    finally:
        _live_end(live)
        if proc is not None:
            proc.terminate()
            try:
                proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                proc.kill()
        shutil.rmtree(profile, ignore_errors=True)
    print("%d pages, peak RAM %s" % (n, peak_mb()))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
