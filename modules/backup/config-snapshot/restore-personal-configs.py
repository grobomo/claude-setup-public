#!/usr/bin/env python3
"""restore-personal-configs.py -- put a saved Claude Code config on this server.

The reverse of save-personal-configs.py, using its MAP (home path ->
snapshot path): Claude settings, CLAUDE.md, keybindings, skills,
~/.tmux.conf and the saved ~/.bashrc.d files.

Usage:
  restore-personal-configs.py [--from DIR] [--apply]
  DIR default: $SNAPSHOT_LOCAL_ROOT (set in ~/.config/claude-setup/snapshot.env;
  a clone of your private snapshot repo), else <repo>/personal/server
Without --apply it only lists what would change (dry run).
With --apply, every file it replaces is first copied to NAME.bak-<time>.
In settings.json, "~/" is turned back into this server's home folder
(the snapshot wrote the home folder as ~); other files are copied as is.
Afterwards re-run the module installers (they rewrite their own hooks).
Exit codes: 0 ok, 2 usage / snapshot missing.
"""
import argparse, importlib.util, os, shutil, sys, time

HOME = os.path.expanduser("~")
HERE = os.path.dirname(os.path.abspath(__file__))
# Default: SNAPSHOT_LOCAL_ROOT (the private personal repo's server/
# folder, see snapshot.env), else the old in-repo location.
DEFAULT = os.environ.get("SNAPSHOT_LOCAL_ROOT") or os.path.normpath(
    os.path.join(HERE, "..", "..", "..", "personal", "server"))


def load_map():
    spec = importlib.util.spec_from_file_location("save", os.path.join(HERE, "save-personal-configs.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m.MAP


def content(src, rel):
    with open(src, encoding="utf-8") as f:
        s = f.read()
    return s.replace("~/", HOME + "/") if rel == ".claude/settings.json" else s


def plan(src_root):
    """[(rel, dst, new_text, dst_exists)] for files that are new or different.
    rel is the path under HOME."""
    out = []
    for rel, tgt in load_map().items():
        s = os.path.join(src_root, tgt)
        if os.path.isfile(s):
            out.append((s, rel))
        elif os.path.isdir(s):
            for d, _, ns in os.walk(s):
                for n in sorted(ns):
                    f = os.path.join(d, n)
                    out.append((f, os.path.join(rel, os.path.relpath(f, s))))
    todo = []
    for s, rel in out:
        t = os.path.join(HOME, rel)
        new = content(s, rel)
        if os.path.isfile(t):
            with open(t, encoding="utf-8", errors="replace") as f:
                if f.read() == new:
                    continue
        todo.append((rel, t, new, os.path.exists(t)))
    return todo


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--from", dest="src", default=DEFAULT)
    ap.add_argument("--apply", action="store_true")
    a = ap.parse_args(argv)
    if not os.path.isdir(a.src):
        print(f"snapshot folder not found: {a.src}", file=sys.stderr)
        return 2
    todo = plan(a.src)
    if not todo:
        print("nothing to restore: home already matches the snapshot")
        return 0
    stamp = time.strftime("%Y%m%d-%H%M%S")
    for rel, t, new, exists in todo:
        word = "replace" if exists else "new"
        if not a.apply:
            print(f"would {word}: ~/{rel}")
            continue
        os.makedirs(os.path.dirname(t), exist_ok=True)
        if exists:
            shutil.copy2(t, f"{t}.bak-{stamp}")
        with open(t, "w", encoding="utf-8") as f:
            f.write(new)
        print(f"{word}: ~/{rel}" + (f" (old copy: {os.path.basename(t)}.bak-{stamp})" if exists else ""))
    if not a.apply:
        print(f"dry run: {len(todo)} file(s). Run again with --apply to write.")
    else:
        print("done. Next: re-run the module installers (they rewrite their hooks).")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
