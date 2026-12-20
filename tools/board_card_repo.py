"""board_card_repo: which repo `tools/board` files cards in (#1689, B9a).

Thin layer over board_repo (#1686). Kept apart so tools/board does not
change how the card-repo audit (#1687) sees it until its allowlist line
is cleaned up by the later B9b card.
worker_repo(default): the worker repo (REPO), default if none is known.
add_repo(manager, default): the manager repo when manager is True
(MANAGER_REPO set), else the worker repo. Unset MANAGER_REPO: same repo.
"""
import board_repo


def worker_repo(default=""):
    return board_repo.board_repo() or default


def add_repo(manager, default=""):
    if manager:
        return board_repo.manager_repo() or default
    return worker_repo(default)
