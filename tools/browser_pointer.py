"""browser_pointer: tell workers the comms-app browser tool exists (#4849).

POINTER        text for the worker and fix prompts
is_no_browser  True if a FLAG text says there is no browser/playwright/JS engine
answer_note    the card note for a machine answer (image present) or for the
               manager (image missing; carries the podman output)
"""
import re

POINTER = ("\nBrowser: this account has the browser image (localhost/claude-browser). "
           "Run tools/check-comms-app-browser (the CI browser check on your worktree); "
           "tools/check-comms-app-browser --run SCRIPT DIR runs your own script "
           "(repo-relative SCRIPT) against the sample-data app and copies its output "
           "to DIR (lesson 4531). Never flag \"no browser\" or \"playwright not "
           "installed\" before you have run it.\n")

_NO_BROWSER = re.compile(
    r"no (?:headless )?(?:browser|chrom(?:e|ium)|playwright|js engine|javascript engine)"
    r"|(?:browser|playwright|chrom(?:e|ium))\b[^.\n]{0,30}\bnot (?:installed|available|found)"
    r"|(?:lacks?|without|missing)\b[^.\n]{0,20}\b(?:browser|playwright)", re.I)


def is_no_browser(text):
    return bool(_NO_BROWSER.search(text or ""))


def answer_note(worker, image_ok, podman_out=""):
    if image_ok:
        return (f"{worker} flagged 'no browser'; the image is there. Use "
                "tools/check-comms-app-browser (or --run SCRIPT DIR, lesson 4531). "
                "Retrying once.")
    return (f"{worker} flagged 'no browser' and its podman has no browser image: "
            f"{' '.join((podman_out or '(no output)').split())[:300]}")
