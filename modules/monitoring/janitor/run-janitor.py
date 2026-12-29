#!/usr/bin/python3 -I
"""run-janitor.py: move old files from allow-listed roots to a
purgatory, delete purgatory files later only when backed up (#3975).

Usage:
  run-janitor.py [--apply] [--conf FILE]   sweep (default: dry run)
  run-janitor.py restore PATH              put one file back

Sweep, per root in janitor-roots.conf (nothing else is touched):
 1. delete: a purgatory file moved in over 60 days ago is deleted
    only if --apply, the delete flag file exists, and a backup holds
    it (git: the blob is in the repo and `git log -- PATH` names a
    commit; or `restic find` lists the path with the same size).
    Otherwise it stays and the skip is logged with the reason.
 2. move: a regular file whose max(mtime, atime) is over 30 days
    old moves to PURG/NAME/RELPATH (same filesystem, st_dev
    checked), unless a repo file or a systemd user unit names it.
Worktrees (#4068): each `.wt*` worktree directly under REPO whose
dir mtime is over 30 days old is removed with `git worktree remove`
(never --force), only with --apply and the delete flag. Skipped and
logged: a dirty or untracked tree, a HEAD with commits no remote
has, a locked worktree. Without the flag it only logs the plan.
Symlinks are refused and never followed: the walk does not enter
symlinked dirs, and every open/rename goes through dir fds opened
with O_NOFOLLOW (lesson 720). The delete step runs before the move
step, so a file never moves and dies in one run.
Every real move, skip, restore and delete is one JSON line in
STATE/janitor/log.jsonl: time, action, path, size, sha256, rule,
backup_ref, reason. A dry run logs nothing and prints the report.

Env (tests): JANITOR_STATE (default ~/.local/state/claude-setup/
janitor), JANITOR_NOW (epoch), JANITOR_RESTIC (restic command),
JANITOR_DELETE_FLAG (default ~/.config/claude-setup/
janitor-delete.enabled), JANITOR_REPO (repo to grep for
references), JANITOR_UNIT_DIR (default ~/.config/systemd/user).
Exit 0; 1 on a restore failure; 2 on usage.
"""
import hashlib
import json
import os
import stat
import subprocess
import sys
import time

MOVE_DAYS, DELETE_DAYS = 30, 60
DAY = 86400
HOME = os.path.expanduser("~")
XDG = os.environ.get("XDG_STATE_HOME") or os.path.join(HOME, ".local/state")
STATE_BASE = os.path.join(XDG, "claude-setup")
HERE = os.path.dirname(os.path.abspath(__file__))
STATE = os.environ.get("JANITOR_STATE") or os.path.join(STATE_BASE, "janitor")
PURG = os.path.join(STATE, "purgatory")
LOG = os.path.join(STATE, "log.jsonl")
NOW = float(os.environ.get("JANITOR_NOW") or time.time())
RESTIC = os.environ.get("JANITOR_RESTIC", "restic")
FLAG = os.environ.get("JANITOR_DELETE_FLAG") or os.path.join(
    HOME, ".config/claude-setup/janitor-delete.enabled")
REPO = os.environ.get("JANITOR_REPO") or os.path.abspath(
    os.path.join(HERE, "../../.."))
UNITS = os.environ.get("JANITOR_UNIT_DIR") or os.path.join(
    HOME, ".config/systemd/user")
DIRF = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
COUNT = {}


def log(apply, action, path, size=None, sha=None, rule="",
        ref=None, reason=""):
    COUNT[action] = COUNT.get(action, 0) + 1
    if not apply:
        print(f"would {action}: {path} ({reason or rule})")
        return
    os.makedirs(STATE, exist_ok=True)
    rec = {"time": time.strftime("%Y-%m-%dT%H:%M:%S%z"), "action": action,
           "path": path, "size": size, "sha256": sha, "rule": rule,
           "backup_ref": ref, "reason": reason}
    with open(LOG, "a", encoding="utf-8") as f:
        f.write(json.dumps(rec) + "\n")


def read_roots(conf):
    roots = []
    with open(conf, encoding="utf-8") as f:
        for line in f:
            line = line.split("#", 1)[0].split()
            if len(line) != 2:
                continue
            name, path = line
            path = path.replace("$HOME", HOME).replace("$STATE", STATE_BASE)
            roots.append((name, os.path.abspath(path)))
    return roots


def open_dir(base, parts, create=False):
    """fd of base/parts..., never through a symlink (O_NOFOLLOW)."""
    fd = os.open(base, DIRF)
    try:
        for p in parts:
            if create:
                try:
                    os.mkdir(p, 0o700, dir_fd=fd)
                except FileExistsError:
                    pass
            nfd = os.open(p, DIRF, dir_fd=fd)
            os.close(fd)
            fd = nfd
    except OSError:
        os.close(fd)
        raise
    return fd


def read_file(dfd, name):
    """(size, sha256, git blob id) of a regular file, no symlinks."""
    # O_NOATIME: reading for the hash must not make the file "new"
    # (a dry run would otherwise reset every age it looked at)
    fl = os.O_RDONLY | os.O_NOFOLLOW
    try:
        fd = os.open(name, fl | os.O_NOATIME, dir_fd=dfd)
    except PermissionError:
        fd = os.open(name, fl, dir_fd=dfd)
    with os.fdopen(fd, "rb") as f:
        if not stat.S_ISREG(os.fstat(f.fileno()).st_mode):
            raise OSError("not a regular file")
        data = f.read()
    blob = hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()
    return len(data), hashlib.sha256(data).hexdigest(), blob


class Refs:
    """Text of repo files and user units, read once, for 'named?'."""
    text = None

    def named(self, path):
        if self.text is None:
            parts = []
            try:
                out = subprocess.run(["git", "-C", REPO, "ls-files", "-z"],
                                     capture_output=True, timeout=60).stdout
                files = [os.path.join(REPO, p.decode(errors="replace"))
                         for p in out.split(b"\0") if p]
            except (OSError, subprocess.SubprocessError):
                files = []
            for d, _, fs in os.walk(UNITS):
                files += [os.path.join(d, x) for x in fs]
            for p in files:
                try:
                    with open(p, "rb") as f:
                        parts.append(f.read(2 << 20).decode(errors="replace"))
                except OSError:
                    pass
            self.text = "\n".join(parts)
        forms = [path]
        if path.startswith(HOME + "/"):
            rel = path[len(HOME) + 1:]
            forms += ["~/" + rel, "$HOME/" + rel, "%h/" + rel]
        return any(x in self.text for x in forms)


def backup_ref(orig, size, blob):
    """'git:COMMIT' or 'restic:SNAP' if a backup holds it, else None."""
    d = os.path.dirname(orig)
    while d != "/" and not os.path.isdir(d):
        d = os.path.dirname(d)
    git = ["git", "-C", d]
    try:
        top = subprocess.run(git + ["rev-parse", "--show-toplevel"],
                             capture_output=True, text=True, timeout=30)
        if top.returncode == 0:
            top = top.stdout.strip()
            g = ["git", "-C", top]
            has = subprocess.run(g + ["cat-file", "-e", blob],
                                 capture_output=True, timeout=30)
            c = subprocess.run(g + ["log", "-1", "--format=%H", "--",
                                    os.path.relpath(orig, top)],
                               capture_output=True, text=True, timeout=60)
            if has.returncode == 0 and c.stdout.strip():
                return "git:" + c.stdout.strip()
    except (OSError, subprocess.SubprocessError):
        pass
    try:
        r = subprocess.run([RESTIC, "find", "--json", orig],
                           capture_output=True, text=True, timeout=300)
        if r.returncode == 0:
            for snap in json.loads(r.stdout or "[]") or []:
                for m in snap.get("matches") or []:
                    if m.get("path") == orig and m.get("size") == size:
                        return "restic:" + str(snap.get("snapshot"))
    except (OSError, subprocess.SubprocessError, ValueError,
            AttributeError):
        pass
    return None


def move_noreplace(n, sfd, dfd):
    """Move n between dir fds; FileExistsError if the target exists.
    os.rename would silently replace it; link() refuses atomically."""
    os.link(n, n, src_dir_fd=sfd, dst_dir_fd=dfd, follow_symlinks=False)
    os.unlink(n, dir_fd=sfd)


def walk(top, skip_real, apply, rule):
    """Yield (dir parts, name, lstat) of files; log symlinks."""
    for d, dirs, files in os.walk(top, followlinks=False):
        if os.path.realpath(d) == skip_real:
            dirs[:] = []
            continue
        rel = os.path.relpath(d, top)
        parts = [] if rel == "." else rel.split(os.sep)
        for n in list(dirs):
            p = os.path.join(d, n)
            # .git holds the backups the delete step trusts; moving
            # its old objects broke `git log` on the next run
            if (n == ".git" or os.path.islink(p)
                    or os.path.realpath(p) == skip_real):
                dirs.remove(n)
                if os.path.islink(p):
                    log(apply, "skip", p, rule=rule,
                        reason="symlinked dir, not followed")
        for n in files:
            p = os.path.join(d, n)
            try:
                st = os.lstat(p)
            except OSError:
                continue
            if stat.S_ISLNK(st.st_mode):
                log(apply, "skip", p, st.st_size, rule=rule,
                    reason="symlink, refused")
            elif stat.S_ISREG(st.st_mode):
                yield parts, n, st


def sweep(roots, apply):
    deletes_on = apply and os.path.exists(FLAG)
    refs = Refs()
    os.makedirs(PURG, mode=0o700, exist_ok=True)
    preal = os.path.realpath(STATE)
    for name, root in roots:
        try:
            rst = os.lstat(root)
        except OSError:
            continue
        if stat.S_ISLNK(rst.st_mode) or not stat.S_ISDIR(rst.st_mode):
            log(apply, "skip", root, rule=name, reason="root not a real dir")
            continue
        if rst.st_dev != os.stat(PURG).st_dev:
            log(apply, "skip", root, rule=name,
                reason="root on another filesystem than the purgatory")
            continue
        pbase = os.path.join(PURG, name)
        # 1. delete old purgatory files (ctime = when moved in)
        if os.path.isdir(pbase) and not os.path.islink(pbase):
            for parts, n, st in walk(pbase, None, apply, name):
                if NOW - st.st_ctime <= DELETE_DAYS * DAY:
                    continue
                p = os.path.join(pbase, *parts, n)
                orig = os.path.join(root, *parts, n)
                try:
                    fd = open_dir(pbase, parts)
                    try:
                        size, sha, blob = read_file(fd, n)
                        ref = backup_ref(orig, size, blob)
                        r = f"{name}: in purgatory > {DELETE_DAYS} d"
                        if not ref:
                            log(apply, "skip", p, size, sha, r,
                                reason="no git or restic backup holds it")
                        elif not deletes_on:
                            log(apply, "skip", p, size, sha, r, ref,
                                "deletes off (no --apply or no flag file)")
                        else:
                            os.unlink(n, dir_fd=fd)
                            log(apply, "delete", p, size, sha, r, ref)
                    finally:
                        os.close(fd)
                except OSError as e:
                    log(apply, "skip", p, rule=name, reason=f"error: {e}")
        # 2. move old files from the root to the purgatory
        for parts, n, st in walk(root, preal, apply, name):
            if NOW - max(st.st_mtime, st.st_atime) <= MOVE_DAYS * DAY:
                continue
            p = os.path.join(root, *parts, n)
            r = f"{name}: unused > {MOVE_DAYS} d"
            if refs.named(p):
                log(apply, "skip", p, st.st_size, rule=r,
                    reason="named in a repo or unit file")
                continue
            try:
                sfd = open_dir(root, parts)
                try:
                    size, sha, _ = read_file(sfd, n)
                    if not apply:
                        log(apply, "move", p, size, sha, r)
                        continue
                    dfd = open_dir(PURG, [name] + parts, create=True)
                    try:
                        move_noreplace(n, sfd, dfd)
                    except FileExistsError:
                        log(apply, "skip", p, size, sha, r,
                            reason="purgatory copy exists, not replaced")
                        continue
                    finally:
                        os.close(dfd)
                    log(apply, "move", p, size, sha, r,
                        reason="to " + os.path.join(pbase, *parts, n))
                finally:
                    os.close(sfd)
            except OSError as e:
                log(apply, "skip", p, rule=r, reason=f"error: {e}")
    worktrees(apply)
    print("janitor: " + (", ".join(f"{k} {v}" for k, v in
                                   sorted(COUNT.items())) or "nothing to do")
          + ("" if apply else " (dry run)"))


def git_out(wt, *args):
    r = subprocess.run(["git", "-C", wt] + list(args),
                       capture_output=True, text=True, timeout=120)
    return r.returncode, r.stdout


def worktrees(apply):
    """Step 3: old .wt* worktrees of REPO via git worktree remove."""
    rule = f"worktrees: .wt* unused > {MOVE_DAYS} d"
    deletes_on = apply and os.path.exists(FLAG)
    try:
        rc, out = git_out(REPO, "worktree", "list", "--porcelain")
    except (OSError, subprocess.SubprocessError):
        return
    if rc != 0:
        return
    for block in out.split("\n\n"):
        lines = block.splitlines()
        if not lines or not lines[0].startswith("worktree "):
            continue
        wt = lines[0][9:]
        if (os.path.dirname(wt) != REPO
                or not os.path.basename(wt).startswith(".wt")
                or os.path.islink(wt) or not os.path.isdir(wt)):
            continue
        try:
            if NOW - os.lstat(wt).st_mtime <= MOVE_DAYS * DAY:
                continue
            why = None
            if any(x.startswith("locked") for x in lines):
                why = "locked"
            else:
                rc, st = git_out(wt, "status", "--porcelain",
                                 "--untracked-files=all")
                rc2, un = git_out(wt, "rev-list", "HEAD", "--not",
                                  "--remotes", "--max-count=1")
                if rc != 0 or rc2 != 0:
                    why = "git status failed"
                elif st.strip():
                    why = "uncommitted or untracked changes"
                elif un.strip():
                    why = "commits no remote has (unpushed)"
        except (OSError, subprocess.SubprocessError) as e:
            log(apply, "skip", wt, rule=rule, reason=f"error: {e}")
            continue
        if why:
            log(apply, "skip", wt, rule=rule, reason=why)
        elif not deletes_on:
            log(apply, "skip" if apply else "worktree-remove", wt,
                rule=rule, reason="deletes off (no --apply or no flag file)")
        else:
            rc, _ = git_out(REPO, "worktree", "remove", wt)
            log(apply, "worktree-remove" if rc == 0 else "skip", wt,
                rule=rule, reason="" if rc == 0 else "git refused removal")


def restore(roots, path):
    path = os.path.abspath(path)
    for name, root in roots:
        pbase = os.path.join(PURG, name)
        for base in (root, pbase):
            if path.startswith(base + "/"):
                rel = path[len(base) + 1:].split("/")
                break
        else:
            continue
        parts, n = rel[:-1], rel[-1]
        orig = os.path.join(root, *rel)
        try:
            sfd = open_dir(PURG, [name] + parts)
            try:
                size, sha, _ = read_file(sfd, n)
                dfd = open_dir(root, parts, create=True)
                try:
                    try:
                        move_noreplace(n, sfd, dfd)
                    except FileExistsError:
                        sys.exit(f"janitor: {orig} exists, not overwritten")
                finally:
                    os.close(dfd)
            finally:
                os.close(sfd)
        except OSError as e:
            sys.exit(f"janitor: cannot restore {orig}: {e}")
        log(True, "restore", orig, size, sha, name)
        print(f"janitor: restored {orig}")
        return
    sys.exit(f"janitor: {path} is not under a janitor root or purgatory")


def main(argv):
    conf, apply, args = os.path.join(HERE, "janitor-roots.conf"), False, []
    it = iter(argv)
    for a in it:
        if a == "--apply":
            apply = True
        elif a == "--dry-run":
            apply = False
        elif a == "--conf":
            conf = next(it, None)
        else:
            args.append(a)
    if not conf:
        print(__doc__, file=sys.stderr)
        return 2
    roots = read_roots(conf)
    if args[:1] == ["restore"] and len(args) == 2:
        restore(roots, args[1])
        return 0
    if args:
        print(__doc__, file=sys.stderr)
        return 2
    sweep(roots, apply)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
