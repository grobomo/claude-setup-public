"""board_repo: the board repo OWNER/NAME, for `secretary say` (#768).

Since #761 the secretary refuses a bare #N when another watched repo
has an item with that number, so machine callers say OWNER/NAME#N.
Source: env REPO, else REPO= in board.env (BOARD_CONFIG, default
~/.config/claude-setup/board.env), the file board and secretary use.
full_ref(n) -> "OWNER/NAME#N", or "" when no valid repo is known:
the caller then skips the post (logs it), never sends a bare #N.
"""
import os
import re

REPO_RE = re.compile(r"[\w.-]+/[\w.-]+")


def board_repo():
    r = os.environ.get("REPO", "")
    if not r:
        cfg = os.environ.get("BOARD_CONFIG") or os.path.expanduser(
            "~/.config/claude-setup/board.env")
        try:
            for line in open(cfg, encoding="utf-8"):
                if line.startswith("REPO="):
                    r = line.split("=", 1)[1].strip().strip('"')
        except OSError:
            pass
    return r if REPO_RE.fullmatch(r) else ""


def full_ref(n):
    """n: 7, "7" or "#7" -> "OWNER/NAME#7"; "" if repo or n is bad."""
    n = str(n).lstrip("#")
    r = board_repo()
    return f"{r}#{n}" if r and n.isdigit() else ""
