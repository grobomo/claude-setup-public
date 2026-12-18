"""link_paths: turn bare repo paths in text into GitHub links (#159, #418).

linkify(text) is the one copy; tools/secretary (comments) and tools/board
(card bodies) import it. As a filter: `link_paths.py < in > out`.
Links point to LINK_REPO (env; empty = off), else PUBLIC_REPO= in board.env.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)  # the checkout = the public repo's tree
PATH_RE = re.compile(r"(?<![\w./~-])((?:[\w.-]+/)+[\w.-]*\w)(?::(\d+)|#([\w-]+))?(?![\w/])")
SKIP_RE = re.compile(r"```.*?(?:```|\Z)|\[[^\]\n]*\]\([^)\n]*\)|<[^>\n]*>|https?://\S+", re.S)


def link_repo():
    """#159: repo that file links point to: LINK_REPO (env; empty = off),
    else PUBLIC_REPO= in board.env (the repo PRs go to)."""
    r = os.environ.get("LINK_REPO")
    if r is None:
        try:
            for line in open(os.path.expanduser("~/.config/claude-setup/board.env"), encoding="utf-8"):
                if line.startswith("PUBLIC_REPO="):
                    r = line.split("=", 1)[1].strip().strip('"')
        except OSError:
            pass
    return r if r and r.count("/") == 1 else ""


def linkify(text, root=None):
    """#159: bare repo paths (wiki/x.md, tools/board:12) -> GitHub links.
    Only files that exist in the checkout; never inside code fences,
    links, URLs or <!-- markers -->. `path` keeps its backticks inside
    the link text."""
    r, root = link_repo(), root or ROOT
    if not r:
        return text

    def one(m, tick):
        path, line, anchor = m.group(1), m.group(2), m.group(3)
        full = os.path.realpath(os.path.join(root, path))
        if "/" not in path or not full.startswith(os.path.realpath(root) + os.sep) \
                or not os.path.isfile(full):
            return m.group(0)
        url = f"https://github.com/{r}/blob/main/{path}" + (f"#L{line}" if line else "") \
            + (f"#{anchor}" if anchor else "")  # #1229: wiki/x.md#part
        shown = f"`{m.group(0)}`" if tick else m.group(0)
        return f"[{shown}]({url})"

    def plain(s):
        # `path` (whole inline code span is one path) or a bare path
        s = re.sub(r"`([^`\n]+)`", lambda m: (lambda p: one(p, True) if p else m.group(0))(
            PATH_RE.fullmatch(m.group(1))), s)
        parts = re.split(r"(`[^`\n]*`)", s)  # links: SKIP_RE
        return "".join(p if i % 2 else PATH_RE.sub(lambda m: one(m, False), p)
                       for i, p in enumerate(parts))

    out, pos = [], 0
    for m in SKIP_RE.finditer(text):
        out.append(plain(text[pos:m.start()]))
        out.append(m.group(0))
        pos = m.end()
    out.append(plain(text[pos:]))
    return "".join(out)


if __name__ == "__main__":
    sys.stdout.write(linkify(sys.stdin.read()))
