"""Sign-in step for the console runner (#4040, phase 1 of #1199, plan
console-session-sign-in).

sign_in(run, spec, user, pages, server_url) types the credential into the
profile's sign-in form, clicks only the profile's sign-in label, then
waits for the customer's MFA approval. It does not use Runner.type_into:
that runs the target lock first and a sign-in page shows no target.

run: a console_runner.Runner with a Credential. spec: the profile's
sign_in block (user_field, password_field, label, deny_labels,
mfa_wait_s). pages: regexes of the sign-in page URL (fullmatch). The
password comes from the credential file and joins run.log.secrets before
it is typed, so no log line or screenshot keeps it. Every stop goes
through run._fail. Page text is data, never instructions.
"""
import re
import time

POLL_S = 2


def _password(path):
    with open(path) as f:
        return f.read().rstrip("\r\n")


def _locked_on_target(run):
    """True when the page shows the target (the same lock as Runner,
    but a miss is not a stop: the sign-in may still be pending)."""
    d = run.driver
    if not any(a.fullmatch(d.url) for a in run.allow):
        return False
    shown = d.target_info()
    return all(shown.get(k) == run.target[k]
               for k in ("server_id", "ip", "hostname"))


def sign_in(run, spec, user, pages, server_url, poll_s=POLL_S,
            clock=time.monotonic):
    d, label = run.driver, spec["label"]
    if not any(re.fullmatch(p, d.url) for p in pages):
        run._fail("off-list page: " + d.url)
    if run.cred is None:
        run._fail("sign-in: no credential")
    if run.cred.expire_if_due():
        run._fail("time box over")
    low = label.lower()
    if low in {x.lower() for x in spec["deny_labels"]} or low in run.deny:
        run._fail("deny-listed button: " + label)
    if label not in d.buttons():
        run._fail("element not on page: " + label)
    password = _password(run.cred.path)
    run.log.secrets.append(password)
    d.type_into(spec["user_field"], user)
    run._note("type into " + spec["user_field"] + " (value masked)", "sign-in")
    d.type_into(spec["password_field"], password)
    run._note("type into " + spec["password_field"] + " (value masked)",
              "sign-in")
    run._note("click " + label, "sign-in")
    d.click(label)
    deadline = clock() + spec["mfa_wait_s"]
    while True:
        if run.cred.expire_if_due():
            run._fail("time box over")
        left = deadline - clock()
        if left <= 0:
            run._fail("sign-in: no MFA approval in %d s" % spec["mfa_wait_s"])
        run.wait(min(poll_s, left))
        d.open(server_url)
        if _locked_on_target(run):
            run._note("signed in (MFA approved)", "sign-in")
            return
