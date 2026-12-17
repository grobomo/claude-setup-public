"""major_digest_rules: what counts as a major event (#1153, #1147).

One rule table, deterministic, no LLM. Event kind -> (level, section).
level is "major" or "routine"; section is where a major event goes in
the digest. Phase 2 (Updates feed) imports classify() so the digest and
the feed never disagree. Unknown kinds are routine (safe default: a
new kind does not flood the digest until someone adds it here).
Plan: wiki/plans/major-updates-digest.md
"""

SECTIONS = ("needs you", "outages", "decisions", "shipped")

RULES = {
    "needs_you":    ("major", "needs you"),
    "p0_open":      ("major", "outages"),
    "p0_close":     ("major", "outages"),
    "deploy_fail":  ("major", "outages"),
    "gsu_fail":     ("major", "outages"),
    "ci_red":       ("major", "outages"),
    "guard_alert":  ("major", "outages"),
    "worker_alarm": ("major", "outages"),
    "decision":     ("major", "decisions"),
    "shipped":      ("major", "shipped"),
    # routine: never in the digest
    "worker_pr":    ("routine", None),
    "worker_merge": ("routine", None),
    "router_note":  ("routine", None),
    "card_move":    ("routine", None),
    "digest":       ("routine", None),
    "deploy_agent": ("routine", None),  # own line under the header (#1213)
}


def classify(kind):
    """-> (level, section); section is None for routine."""
    return RULES.get(kind, ("routine", None))


def is_major(kind):
    return classify(kind)[0] == "major"
