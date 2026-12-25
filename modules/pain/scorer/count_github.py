"""Count merged and reverted PRs from `gh pr list --json` output (#3092).
A revert is a merged PR whose title starts with "Revert". No network here."""
import json


def count(prs):
    merged = reverted = 0
    for p in prs:
        if not p.get("mergedAt"):
            continue
        merged += 1
        if str(p.get("title", "")).startswith("Revert"):
            reverted += 1
    return {"merged": merged, "reverted": reverted}


def count_file(path):
    with open(path, encoding="utf-8") as f:
        return count(json.load(f))
