#!/usr/bin/python3 -I
"""take-app-page-shots.py URL DIR: one phone-size PNG per todo app page.

Same tool as the #513 CI screenshots (modules/comms-app/tests/
take-screenshots.py): Playwright with the installed Chrome
(channel="chrome"), viewport 390x844. Saves DIR/PAGE.png for each
page in PAGES. Used by check-app-pages.sh (#528). Needs the
playwright package and Chrome; without them it exits 2 with one
line saying so. Exit 0 ok, 2 error.
"""
import os, sys

PAGES = {"list": "/", "chat": "/chat", "sketch": "/sketch",
         "stats": "/stats", "alerts": "/alerts",
         "activity": "/activity", "schedule": "/schedule"}


def main(argv):
    if len(argv) != 3:
        print(__doc__.splitlines()[0]); return 2
    base, out = argv[1].rstrip("/"), argv[2]
    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        print("no playwright (python3 -m pip install playwright)")
        return 2
    try:
        with sync_playwright() as p:
            b = p.chromium.launch(channel="chrome")
            page = b.new_page(viewport={"width": 390, "height": 844})
            for name, path in PAGES.items():
                page.goto(base + path, timeout=15000)
                page.wait_for_load_state("networkidle", timeout=15000)
                page.screenshot(path=os.path.join(out, name + ".png"))
            b.close()
    except Exception as e:  # noqa: BLE001 -- one line for the card
        print("screenshot failed: %s" % str(e).splitlines()[0][:120])
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
