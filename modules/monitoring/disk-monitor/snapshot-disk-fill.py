#!/usr/bin/python3 -I
"""Save evidence while / is nearly full (#1198).

Run every minute by a user timer. Cheap path: one `df`. At or above
--at percent (default 90) and at least --every seconds (default 600)
after the last snapshot, write one text file to the snapshot dir:
top 15 `du -x` entries under /tmp, /var/tmp and every home's cache
dirs, plus the top 10 processes by size of open regular files.
Also the running user's own home (depth 2, minus ~/.cache: it has
its own section) (#2450). Only what the user can read is listed. Keeps the newest 20 files.
"unaccounted: N MB" = df used minus the readable `du -xs` of the
path (#1221): what this account could not see. Run the same timer
under each worker account (install-worker-snapshot-timers.sh).
Env for tests: DISK_DF, DISK_DU, DISK_DU_TOTAL, DISK_NOW, SNAP_PROC,
SNAP_ROOTS, SNAP_HOME.
"""
import argparse, glob, os, shlex, subprocess, sys, time

KEEP = 20


def read_df(path):
    """(pct, used KB) from df, or None."""
    cmd = shlex.split(os.environ.get("DISK_DF", "df -P")) + [path]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True,
                             timeout=30, check=True).stdout
        f = out.splitlines()[1].split()
        return int(f[4].rstrip("%")), int(f[2])
    except (OSError, subprocess.SubprocessError, IndexError, ValueError):
        return None


def unaccounted(path, used_kb):
    """Line: df used minus readable du total, in MB (#1221)."""
    cmd = shlex.split(os.environ.get("DISK_DU_TOTAL", "du -xsk")) + [path]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True,
                             timeout=60).stdout
        seen = int(out.split()[0])
    except (OSError, subprocess.TimeoutExpired, IndexError, ValueError):
        return "unaccounted: n/a (du failed)"
    return f"unaccounted: {max(used_kb - seen, 0) // 1024} MB"


def roots():
    env = os.environ.get("SNAP_ROOTS")
    if env is not None:
        return env.split(":") if env else []
    return ["/tmp", "/var/tmp"] + sorted(glob.glob("/home/*/.cache"))


def top_du(root, n=15, skip=None):
    cmd = shlex.split(os.environ.get("DISK_DU", "du -xk -d 2")) + [root]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True,
                             timeout=60).stdout
    except (OSError, subprocess.TimeoutExpired) as e:
        return [f"(du failed: {e})"]
    rows = []
    for line in out.splitlines():
        k, _, p = line.partition("\t")
        if k.isdigit() and not (skip and (p == skip or p.startswith(skip + "/"))):
            rows.append((int(k), p))
    rows.sort(reverse=True)
    return [f"{k // 1024:>8} MB  {p}" for k, p in rows[:n]] or ["(nothing readable)"]


def open_files(n=10):
    base = os.environ.get("SNAP_PROC", "/proc")
    rows = []
    for fd in glob.glob(os.path.join(base, "[0-9]*", "fd", "*")):
        try:
            st = os.stat(fd)
            if not os.path.isfile(fd):
                continue
            target = os.readlink(fd)
            pid = fd.split(os.sep)[-3]
            try:
                with open(os.path.join(base, pid, "comm")) as f:
                    comm = f.read().strip()
            except OSError:
                comm = "?"
            rows.append((st.st_size, pid, comm, target))
        except OSError:
            continue
    rows.sort(reverse=True)
    return [f"{s // 1048576:>8} MB  pid {p} {c}  {t}"
            for s, p, c, t in rows[:n]] or ["(none readable)"]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--path", default="/")
    ap.add_argument("--at", type=int, default=90)
    ap.add_argument("--every", type=int, default=600)
    ap.add_argument("--dir", default=os.path.expanduser(
        "~/.local/state/claude-setup/disk-snapshots"))
    a = ap.parse_args()
    df = read_df(a.path)
    if df is None:
        print("snapshot-disk-fill: cannot read df", file=sys.stderr)
        return 2
    pct, used = df
    if pct < a.at:
        print(f"disk {pct}%: no snapshot")
        return 0
    t = float(os.environ.get("DISK_NOW") or time.time())
    old = sorted(glob.glob(os.path.join(a.dir, "snapshot-*.txt")))
    if old and t - os.path.getmtime(old[-1]) < a.every:
        print(f"disk {pct}%: last snapshot under {a.every} s ago")
        return 0
    lines = [f"disk {a.path} {pct}% at "
             f"{time.strftime('%Y-%m-%d %H:%M:%S', time.localtime(t))}",
             unaccounted(a.path, used), ""]
    for r in roots():
        lines += [f"== biggest under {r} (du -x)"] + top_du(r) + [""]
    home = os.environ.get("SNAP_HOME") or os.path.expanduser("~")
    lines += [f"== biggest under {home} (du -x, own home, no .cache)"]
    lines += top_du(home, skip=os.path.join(home, ".cache")) + [""]
    lines += ["== open files by size (readable processes only)"]
    lines += open_files()
    os.makedirs(a.dir, exist_ok=True)
    name = os.path.join(a.dir, time.strftime("snapshot-%Y%m%d-%H%M%S.txt",
                                             time.localtime(t)))
    tmp = name + ".tmp"
    with open(tmp, "w") as f:
        f.write("\n".join(lines) + "\n")
    os.utime(tmp, (t, t))
    os.replace(tmp, name)
    for p in sorted(glob.glob(os.path.join(a.dir, "snapshot-*.txt")))[:-KEEP]:
        os.unlink(p)
    print(f"disk {pct}%: snapshot {name}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
