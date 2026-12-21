# Lesson: when converting a tool to the repo resolver, decide per call whether the card is a worker or a manager card (#1692)
Topics: board-and-github shell-and-scripts

Four tools read or wrote cards from one REPO. With a split (MANAGER_REPO set) that is wrong for some calls and right for others: notes on cards named in commits and QA-note cards are worker cards; "UX walk due", new gsu/fleet cards and the manager's comments are manager cards. A blind swap to manager_full_ref would have moved the QA reads. Shell tools get the repo from `python3 -I tools/board_repo.py repo|manager`.

Check: run each tool with a split config and a single config and assert the repo in the fake gh log (tests/test_card_repo_resolver_misc.sh). Converting a tool makes tools/check-card-repo-audit report its allowlist line as stale; remove the line in a follow-up when the card forbids touching the allowlist.
