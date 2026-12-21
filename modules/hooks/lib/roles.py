"""roles.py - which role a hook run has (#1758).

CLAUDE_ROLE unset or empty: a session started by hand, role operator
(master 6.13). A role named in KNOWN has its own rows (the policy table,
Phase 4 step 6, adds them). Any other value is unknown and gets the safe
default policy, never operator: a typo must not widen rights.
"""
import os

OPERATOR = "operator"
SAFE = "safe-default"
# Only operator until step 6 brings the policy table; every other name
# is treated as unknown (safe default), which is the safe direction.
KNOWN = frozenset({OPERATOR})


def effective_role(env=None):
    """(role as set, policy name used)."""
    env = os.environ if env is None else env
    raw = (env.get("CLAUDE_ROLE") or "").strip()
    if not raw:
        return OPERATOR, OPERATOR
    return raw, (raw if raw in KNOWN else SAFE)
