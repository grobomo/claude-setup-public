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


def _setting(key):
    r = os.environ.get(key, "")
    if not r:
        cfg = os.environ.get("BOARD_CONFIG") or os.path.expanduser(
            "~/.config/claude-setup/board.env")
        try:
            for line in open(cfg, encoding="utf-8"):
                if line.startswith(key + "="):
                    r = line.split("=", 1)[1].strip().strip('"')
        except OSError:
            pass
    return r if REPO_RE.fullmatch(r) else ""


def board_repo():
    return _setting("REPO")


def manager_repo():
    """Manager repo (B9a, #1686): env MANAGER_REPO or MANAGER_REPO= in
    board.env. Unset or bad: the worker repo, so nothing changes."""
    return _setting("MANAGER_REPO") or board_repo()


def full_ref(n):
    """n: 7, "7" or "#7" -> "OWNER/NAME#7"; "" if repo or n is bad."""
    n = str(n).lstrip("#")
    r = board_repo()
    return f"{r}#{n}" if r and n.isdigit() else ""


def manager_full_ref(n):
    """Like full_ref(n), in the manager repo (worker repo if unset)."""
    n = str(n).lstrip("#")
    r = manager_repo()
    return f"{r}#{n}" if r and n.isdigit() else ""


def is_manager_repo(ref):
    """ref: "OWNER/NAME#N" or "OWNER/NAME". True if it is the manager
    repo and that differs from the worker repo (else False: with no
    split every ref is a worker ref)."""
    m, w = manager_repo(), board_repo()
    return bool(m) and m != w and ref.split("#", 1)[0] == m


def resolve_bare(n, exists):
    """Bare #N -> full ref. exists(repo, n) -> bool says if the item
    is in that repo. In both repos: "" (refuse, never guess)."""
    n = str(n).lstrip("#")
    w, m = board_repo(), manager_repo()
    if not n.isdigit() or not w:
        return ""
    if m == w:
        return f"{w}#{n}"
    inw, inm = exists(w, n), exists(m, n)
    if inw and inm:
        return ""
    return f"{m}#{n}" if inm else (f"{w}#{n}" if inw else "")


if __name__ == "__main__":
    # Shell callers (B9b, #1692): board_repo.py repo|manager|full_ref N|
    # manager_full_ref N. Prints the value; exit 1 and nothing if unknown.
    import sys
    _a = sys.argv[1:]
    _f = {"repo": board_repo, "manager": manager_repo}
    _g = {"full_ref": full_ref, "manager_full_ref": manager_full_ref}
    if len(_a) == 1 and _a[0] in _f:
        _v = _f[_a[0]]()
    elif len(_a) == 2 and _a[0] in _g:
        _v = _g[_a[0]](_a[1])
    else:
        print("usage: board_repo.py repo|manager|full_ref N|manager_full_ref N",
              file=sys.stderr)
        sys.exit(2)
    if _v:
        print(_v)
    sys.exit(0 if _v else 1)
