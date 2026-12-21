"""shadow.py - shadow mode for the hook dispatcher (#1772).

HOOK_MODE=shadow: the dispatcher decides as usual, logs what it WOULD
have done ("would deny: ROW", "would block: ErrorName") and allows the
call. Any other value (or unset) is enforce mode: an unknown value never
turns shadow on. Pure functions, no I/O: dispatch.py does the logging.
"""


def is_shadow(env):
    return (env.get("HOOK_MODE") or "").strip() == "shadow"


def would_deny(row):
    return "would deny: %s" % row


def would_block(err_name):
    return "would block: %s" % err_name
