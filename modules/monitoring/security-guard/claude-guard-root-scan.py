#!/usr/bin/python3 -I
"""Root scan for the security guard (#258 phase 3).

Runs as root from a system timer (claude-guard-root-scan.timer) and
writes /var/lib/claude-guard/root-scan.json (root:root 644). The claude
user can read the file but not write it, so a claude-side tamper cannot
hide sudoers drift. The JSON holds hashes, modes, counts and names only,
never sudoers rule text (plan: wiki/plans/security-guard.md).

  claude-guard-root-scan                 scan, write the JSON
  claude-guard-root-scan --stdout        scan, print the JSON only
  claude-guard-root-scan --test-root DIR (tests) read files under DIR,
                                         run fake tools from DIR/bin,
                                         write DIR/var/lib/claude-guard

Never reads environment variables: it runs as root. Refuses
--test-root when run as root (it would run DIR/bin/* as root).
"""
import hashlib, json, os, re, stat, subprocess, sys, time

VERSION = 1
SUDOERS = "/etc/sudoers"
SUDOERS_D = "/etc/sudoers.d"
SBIN = "/usr/local/sbin"
PASSWD = "/etc/passwd"
GROUP = "/etc/group"
OUT_DIR = "/var/lib/claude-guard"
TOOLS = {"visudo": "/usr/sbin/visudo", "sudo": "/usr/bin/sudo",
         "sshd": "/usr/sbin/sshd", "wg": "/usr/bin/wg",
         "ausearch": "/usr/sbin/ausearch"}
AUDIT_KEY = "claude-sudoers"
NO_LOGIN = ("nologin", "false", "sync", "shutdown", "halt")
# A rule line of `sudo -l -U U` whose command is ALL, e.g.
# "    (ALL) NOPASSWD: ALL" or "    (root) ALL".
ALL_RULE = re.compile(r"^\s*\([^)]*\)\s+(?:[A-Z_]+:\s*)*ALL\s*$")


def sha(b):
    return hashlib.sha256(b).hexdigest()


class Scan:
    def __init__(self, root=""):
        self.root = root.rstrip("/")
        self.errors = []
        # files must be owned by root; in a test root, by the tester
        self.owner = os.getuid() if self.root else 0

    def p(self, path):
        return self.root + path

    def tool(self, name):
        return self.root + "/bin/" + name if self.root else TOOLS[name]

    def run(self, argv, ok=(0,)):
        """(rc, stdout bytes); an error is noted, never raised."""
        try:
            r = subprocess.run(argv, capture_output=True, timeout=60,
                               env={"PATH": "/usr/sbin:/usr/bin", "LC_ALL": "C"})
        except Exception as x:
            self.errors.append("%s: %s" % (os.path.basename(argv[0]), type(x).__name__))
            return None, b""
        if r.returncode not in ok:
            self.errors.append("%s rc %d" % (os.path.basename(argv[0]), r.returncode))
        return r.returncode, r.stdout

    def file_info(self, path):
        """sha256, owner, mode; bad = sudo would ignore or anyone could edit."""
        st = os.lstat(self.p(path))
        info = {"owner": "%d:%d" % (st.st_uid, st.st_gid),
                "mode": "%o" % stat.S_IMODE(st.st_mode)}
        if stat.S_ISREG(st.st_mode):
            with open(self.p(path), "rb") as f:
                info["sha256"] = sha(f.read())
        else:
            info["type"] = "not a regular file"
        # sudo wants root-owned files not writable by group/other
        # (sudoers(5)); it skips or refuses the rest without a loud error.
        bad = []
        if st.st_uid != self.owner:
            bad.append("owner not root")
        if st.st_mode & 0o022:
            bad.append("group/other writable")
        if not stat.S_ISREG(st.st_mode):
            bad.append("not a regular file")
        if bad:
            info["bad"] = ", ".join(bad)
        return info

    def sudoers(self):
        files = {}
        for path in [SUDOERS] + sorted(
                SUDOERS_D + "/" + n for n in os.listdir(self.p(SUDOERS_D))):
            try:
                files[path] = self.file_info(path)
            except OSError as x:
                files[path] = {"error": type(x).__name__}
        return files

    def login_users(self):
        users = ["root"]
        with open(self.p(PASSWD)) as f:
            for line in f:
                p = line.rstrip("\n").split(":")
                if len(p) >= 7 and p[2].isdigit() and int(p[2]) >= 1000 \
                        and os.path.basename(p[6]) not in NO_LOGIN:
                    users.append(p[0])
        return sorted(set(users))

    def rights(self, user):
        rc, out = self.run([self.tool("sudo"), "-n", "-l", "-U", user], ok=(0, 1))
        text = out.decode("utf-8", "replace")
        rules, on = [], False
        for line in text.splitlines():
            if "may run the following commands" in line:
                on = True
            elif on and line.strip():
                rules.append(line)
        return {"sha256": sha(out), "rc": rc,
                "rules": len(rules),
                "nopasswd": sum("NOPASSWD" in r for r in rules),
                "all": sum(bool(ALL_RULE.match(r)) for r in rules)}

    def wheel(self):
        with open(self.p(GROUP)) as f:
            for line in f:
                p = line.rstrip("\n").split(":")
                if p[0] == "wheel" and len(p) >= 4:
                    return sorted(u for u in p[3].split(",") if u)
        return []

    def sbin(self):
        """name -> sha256 of regular files. lstat, never follow a link:
        a link is recorded as {"link": true} (target never read) and
        listed in sbin_bad, like any other non-regular entry."""
        out, bad = {}, []
        d = self.p(SBIN)
        for n in sorted(os.listdir(d)):
            fp = os.path.join(d, n)
            st = os.lstat(fp)
            if stat.S_ISLNK(st.st_mode):
                out[n] = {"link": True}
                bad.append(n + ": symlink")
            elif stat.S_ISREG(st.st_mode):
                fd = os.open(fp, os.O_RDONLY | os.O_NOFOLLOW)
                with os.fdopen(fd, "rb") as f:
                    out[n] = sha(f.read())
            elif not stat.S_ISDIR(st.st_mode):
                out[n] = {"type": "other"}
                bad.append(n + ": not a regular file")
        self.sbin_bad = bad
        return out

    def wg_peers(self):
        rc, out = self.run([self.tool("wg"), "show", "all", "peers"])
        # "iface<TAB>pubkey": public keys, not secrets
        return sorted(l.split()[-1] for l in out.decode().splitlines() if l.strip())

    def audit_hits(self):
        """Events with key claude-sudoers since the last run: count and
        (auid, exe) pairs. Never the file names or text (decision 0015)."""
        ck = self.p(OUT_DIR + "/ausearch.checkpoint")
        base = [self.tool("ausearch"), "-k", AUDIT_KEY, "-i", "--checkpoint", ck]
        if not os.path.exists(ck):
            base += ["-ts", "recent"]
        rc, out = self.run(base, ok=(0, 1, 10, 11, 12))
        if rc in (10, 11, 12):  # checkpoint lost (log rotated): man ausearch
            self.errors = [e for e in self.errors if not e.startswith("ausearch")]
            rc, out = self.run(base + ["-ts", "checkpoint"], ok=(0, 1))
        pairs, n = {}, 0
        for line in out.decode("utf-8", "replace").splitlines():
            if not line.startswith("type=SYSCALL"):
                continue
            n += 1
            a = re.search(r"\bauid=(\S+)", line)
            e = re.search(r"\bexe=(\S+)", line)
            k = "%s %s" % (a.group(1) if a else "?", e.group(1) if e else "?")
            pairs[k] = pairs.get(k, 0) + 1
        return {"count": n,
                "by": [{"auid": k.split(" ", 1)[0], "exe": k.split(" ", 1)[1], "n": v}
                       for k, v in sorted(pairs.items())[:20]]}

    def part(self, name, fn):
        try:
            return fn()
        except Exception as x:
            self.errors.append("%s: %s" % (name, type(x).__name__))
            return None

    def scan(self):
        rc, _ = self.run([self.tool("visudo"), "-c", "-q"], ok=(0, 1))
        users = self.part("users", self.login_users) or []
        res = {
            "version": VERSION,
            "time": int(time.time()),
            "sudoers": self.part("sudoers", self.sudoers),
            "visudo_ok": rc == 0,
            "rights": {u: self.part("rights " + u, lambda u=u: self.rights(u)) for u in users},
            "wheel": self.part("wheel", self.wheel),
            "sbin": self.part("sbin", self.sbin),
            "sbin_bad": getattr(self, "sbin_bad", None),
            "sshd_t_sha256": None,
            "wg_peers": self.part("wg", self.wg_peers),
            "audit": self.part("audit", self.audit_hits),
        }
        rc, out = self.run([self.tool("sshd"), "-T"])
        if rc == 0:
            res["sshd_t_sha256"] = sha(out)
        res["errors"] = self.errors
        return res


def write(root, data):
    d = (root.rstrip("/") if root else "") + OUT_DIR
    os.makedirs(d, mode=0o755, exist_ok=True)
    tmp = os.path.join(d, ".root-scan.json.tmp")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o644)
    with os.fdopen(fd, "w") as f:
        json.dump(data, f, sort_keys=True, indent=1)
        f.write("\n")
    os.chmod(tmp, 0o644)
    os.replace(tmp, os.path.join(d, "root-scan.json"))


def refuse_test_root_as_root(euid):
    """--test-root runs DIR/bin/* and writes under DIR: never as root."""
    return euid == 0


def main(a, euid=None):
    root, to_stdout = "", False
    while a:
        if a[0] == "--test-root" and len(a) > 1:
            root, a = a[1], a[2:]
        elif a[0] == "--stdout":
            to_stdout, a = True, a[1:]
        else:
            print(__doc__, file=sys.stderr)
            return 2
    if root and refuse_test_root_as_root(os.geteuid() if euid is None else euid):
        print("claude-guard-root-scan: --test-root refused as root", file=sys.stderr)
        return 2
    data = Scan(root).scan()
    if to_stdout:
        print(json.dumps(data, sort_keys=True, indent=1))
    else:
        write(root, data)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
