"""One shared reader of gh's statusCheckRollup (#3942, part of #1728).

Every gate that judges a PR's CI walks the rollup through runs() or
newest_runs(), never a raw loop: tools/lint-ci-state-helper refuses
a direct loop. Why: an older failed run of a check name that later
passed is not red (#1781, #2074, #3931); each tool used to carry its
own copy of that rule, and the copies drifted.
"""


# GitHub GraphQL CheckConclusionState values (docs.github.com/en/graphql/
# reference/enums#checkconclusionstate); anything else ("", None, a
# placeholder) is no conclusion.
CONCLUSIONS = {"ACTION_REQUIRED", "CANCELLED", "FAILURE", "NEUTRAL",
               "SKIPPED", "STALE", "STARTUP_FAILURE", "SUCCESS",
               "TIMED_OUT"}


def done(c):
    """#4310: one rule for every gate: a CheckRun is finished when its
    status is COMPLETED (or absent) OR its conclusion is set. GitHub
    can leave a job's status at in_progress after it finished (PR
    3777: status in_progress, conclusion success, completedAt set);
    a conclusion is only written at the end, so it wins."""
    if (c.get("conclusion") or "").upper() in CONCLUSIONS:
        return True
    return (c.get("status") or "COMPLETED").upper() == "COMPLETED"


def age_s(c, now):
    """#4310: seconds since a check started (startedAt, else
    createdAt); None when neither is a real time (queued: 0001)."""
    from datetime import datetime
    t = c.get("startedAt") or c.get("createdAt") or ""
    if not t or t.startswith("0001"):
        return None
    try:
        s = datetime.fromisoformat(t.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None
    return max(0, int(now - s))


def newest_runs(rows):
    """#1781: one check run per name, the newest (startedAt, else
    createdAt), so an older failed run on the same head (another
    check suite) does not count. A run not completed yet (queued: no
    or a 0001 start time) is the newest of its name, so the name
    waits. On a tie the later list entry wins. Status contexts pass
    through: one per context already."""
    def rank(c):
        return (not done(c),
                c.get("startedAt") or c.get("createdAt") or "")
    keep = {}
    for i, c in enumerate(rows or []):
        if not isinstance(c, dict):
            continue
        if "name" not in c:
            keep[("s", i)] = c
            continue
        k = ("r", c.get("name"))
        if k not in keep or rank(c) >= rank(keep[k]):
            keep[k] = c
    return list(keep.values())


def runs(pr):
    """newest_runs of a PR dict's statusCheckRollup ([] if none)."""
    if not isinstance(pr, dict):
        return []
    return newest_runs(pr.get("statusCheckRollup"))
