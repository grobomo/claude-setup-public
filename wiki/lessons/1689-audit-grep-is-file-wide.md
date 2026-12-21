# Lesson: the card-repo audit looks for safe words file-wide (#1689)
Topics: board

check-card-repo-audit marks a tool safe if the file contains board_repo, full_ref or manager_repo anywhere. Importing board_repo into tools/board would have made its allowlist line stale (a FAIL). So the repo logic sits in tools/board_card_repo.py and board imports that, leaving the allowlist untouched until the B9b cleanup card.
