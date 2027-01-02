#!/usr/bin/env python3
"""Sample CPU, RAM, disk and PSI once (#5006, part of #1728).

Usage: sample-host-resources.py          one sample, append, print
       sample-host-resources.py --show   print the last sample only

Read only, no sudo, under 1 s. One sample is:
 - load: 1-minute load average (proc_loadavg(5)), CPU count
 - psi: "some" avg60 of /proc/pressure/{cpu,memory,io} (kernel
   Documentation/accounting/psi.rst)
 - ram: MemAvailable and MemTotal in MB (proc_meminfo(5))
 - disk: free MB and used % of the file system holding $HOME
 - groups: top 5 leaf cgroups by CPU % of one CPU since the last
   sample (cpu.stat usage_usec delta, cgroup v2 docs)
Writes STATE/latest.json and appends to STATE/samples.jsonl (kept
to the last KEEP rows: 1440 = 24 h at one per minute). The
clock fast lane runs it every minute (user-jobs-fast.d).
Env (tests): RES_PROC_ROOT, RES_CGROUP_ROOT, RES_DISK_PATH,
RES_STATE, RES_NOW.
"""
import json
import os
import sys
import time

PROC = os.environ.get("RES_PROC_ROOT", "/proc")
CG = os.environ.get("RES_CGROUP_ROOT", "/sys/fs/cgroup")
DISK = os.environ.get("RES_DISK_PATH") or os.path.expanduser("~")
STATE = os.environ.get("RES_STATE") or os.path.join(
    os.path.expanduser("~"), ".local/state/claude-setup/host-resources")
KEEP = 1440
TOP = 5
W = 38


def read(path):
    try:
        with open(path, errors="replace") as f:
            return f.read()
    except OSError:
        return ""


def psi(name):
    for line in read(os.path.join(PROC, "pressure", name)).splitlines():
        if line.startswith("some"):
            d = dict(p.split("=", 1) for p in line.split()[1:] if "=" in p)
            try:
                return float(d.get("avg60", ""))
            except ValueError:
                return None
    return None


def meminfo():
    out = {}
    for line in read(os.path.join(PROC, "meminfo")).splitlines():
        k, _, v = line.partition(":")
        f = v.split()
        if f and f[0].isdigit():
            out[k] = int(f[0]) // 1024
    return out.get("MemAvailable"), out.get("MemTotal")


def usage():
    """leaf cgroup (relative path) -> usage_usec"""
    out = {}
    for d, subs, files in os.walk(CG):
        if subs or "cpu.stat" not in files:
            continue
        for line in read(os.path.join(d, "cpu.stat")).splitlines():
            k, _, v = line.partition(" ")
            if k == "usage_usec" and v.strip().isdigit():
                out[os.path.relpath(d, CG)] = int(v)
    return out


def sample(now, prev):
    try:
        load = float(read(os.path.join(PROC, "loadavg")).split()[0])
    except (IndexError, ValueError):
        load = None
    avail, total = meminfo()
    try:
        st = os.statvfs(DISK)
        free = st.f_bavail * st.f_frsize // 2**20
        size = st.f_blocks * st.f_frsize // 2**20
        used = round(100 * (size - free) / size) if size else None
    except OSError:
        free = used = None
    use = usage()
    groups = []
    dt = now - prev.get("t", 0) if prev else 0
    old = prev.get("usage", {}) if prev else {}
    if dt > 0:
        for k, v in use.items():
            if k in old and v >= old[k]:
                groups.append([k, round((v - old[k]) / (dt * 1e4), 1)])
        groups.sort(key=lambda g: -g[1])
    return {"t": now, "load": load, "cpus": os.cpu_count(),
            "psi_cpu": psi("cpu"), "psi_mem": psi("memory"),
            "psi_io": psi("io"), "ram_avail_mb": avail,
            "ram_total_mb": total, "disk_free_mb": free,
            "disk_used_pct": used, "groups": groups[:TOP],
            "usage": use}


def show(s):
    """Phone view, every line <= 38 columns."""
    t = time.strftime("%H:%M", time.localtime(s["t"]))
    rows = ["host %s  load %s / %s CPU" % (t, s["load"], s["cpus"]),
            "psi cpu %s mem %s io %s" % (s["psi_cpu"], s["psi_mem"],
                                         s["psi_io"]),
            "ram %s of %s MB free" % (s["ram_avail_mb"],
                                      s["ram_total_mb"]),
            "disk %s MB free, %s%% used" % (s["disk_free_mb"],
                                            s["disk_used_pct"])]
    for name, pct in s["groups"]:
        name = os.path.basename(name)
        rows.append("%5.1f%% %s" % (pct, name[:W - 7]))
    return "\n".join(r[:W] for r in rows)


def main(argv):
    os.makedirs(STATE, exist_ok=True)
    latest = os.path.join(STATE, "latest.json")
    try:
        prev = json.loads(read(latest) or "{}")
    except ValueError:
        prev = {}
    if argv[1:] == ["--show"]:
        if not prev:
            print("no sample yet")
            return 1
        print(show(prev))
        return 0
    now = float(os.environ.get("RES_NOW") or time.time())
    s = sample(now, prev)
    tmp = latest + ".tmp"
    with open(tmp, "w") as f:
        json.dump(s, f)
    os.replace(tmp, latest)
    log = os.path.join(STATE, "samples.jsonl")
    row = dict(s)
    del row["usage"]
    lines = read(log).splitlines()[-(KEEP - 1):]
    lines.append(json.dumps(row))
    with open(log + ".tmp", "w") as f:
        f.write("\n".join(lines) + "\n")
    os.replace(log + ".tmp", log)
    print(show(s))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
