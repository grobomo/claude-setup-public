"""One shared reader of gh's statusCheckRollup (#3942, part of #1728).

Every gate that judges a PR's CI walks the rollup through runs() or
newest_runs(), never a raw loop: tools/lint-ci-state-helper refuses
a direct loop. Why: an older failed run of a check name that later
passed is not red (#1781, #2074, #3931); each tool used to carry its
own copy of that rule, and the copies drifted.
"""


def newest_runs(rows):
    """#1781: one check run per name, the newest (startedAt, else
    createdAt), so an older failed run on the same head (another
    check suite) does not count. A run not completed yet (queued: no
    or a 0001 start time) is the newest of its name, so the name
    waits. On a tie the later list entry wins. Status contexts pass
    through: one per context already."""
    def rank(c):
        return ((c.get("status") or "COMPLETED").upper() != "COMPLETED",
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
