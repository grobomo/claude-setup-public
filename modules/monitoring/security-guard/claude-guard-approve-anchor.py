#!/usr/bin/env python3
"""claude-guard-approve-anchor: make a baseline anchor count (#1053).

Security guard phase 4 (#258, 2FA #249). The guard trusts an anchor only
when this root tool wrote it, and it writes it only after a TOTP
approval record for that exact anchor exists.

  claude-guard-approve-anchor text   --baseline FILE
      print the text to approve ("security-guard baseline anchor SHA").
      Needs no root. Use it as `approve.py request --text "$(...)"`.
  claude-guard-approve-anchor accept --baseline FILE --id ID
      root: `approve.py check --id ID --text TEXT --consume` must pass,
      then write ANCHOR_DIR/anchor.json (root:root 644, atomic).
      Exit 0 accepted, 1 not approved, 2 usage or unsafe.

The anchor is the sha256 of the baseline bytes read ONCE (the file is
user-writable; the hash and the text come from the same bytes). Fails
closed. Test hooks --approve-tool and --anchor-dir are refused as root
(they would run a fake tool as root).
"""
import hashlib, json, os, stat, subprocess, sys, time

APPROVE = "/usr/local/libexec/claude-approve/approve.py"
ANCHOR_DIR = "/var/lib/claude-guard-anchor"
MAX_BASELINE = 4 * 1024 * 1024


def text_for(anchor):
    return "security-guard baseline anchor " + anchor


def read_baseline(path):
    """Bytes of a regular file, no symlink, bounded."""
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as f:
        if not stat.S_ISREG(os.fstat(f.fileno()).st_mode):
            raise ValueError("baseline is not a regular file")
        body = f.read(MAX_BASELINE + 1)
    if not body or len(body) > MAX_BASELINE:
        raise ValueError("baseline empty or too big")
    return body


def check_dir(d, need_root):
    st = os.stat(d)
    if not stat.S_ISDIR(st.st_mode) or st.st_mode & 0o022:
        raise ValueError("anchor dir must be a directory not writable by group/others")
    if need_root and st.st_uid != 0:
        raise ValueError("anchor dir not owned by root")


def write_anchor(d, anchor, rid, now=None):
    p = os.path.join(d, "anchor.json")
    tmp = p + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o644)
    with os.fdopen(fd, "w") as f:
        json.dump({"anchor": anchor, "approval_id": rid,
                   "approved": int(now or time.time())}, f, sort_keys=True)
        f.flush()
        os.fsync(f.fileno())
    os.chmod(tmp, 0o644)
    os.replace(tmp, p)


def parse(a):
    o = {"cmd": a[0] if a else "", "baseline": "", "id": "",
         "tool": APPROVE, "dir": ANCHOR_DIR, "hook": False}
    i = 1
    keys = {"--baseline": "baseline", "--id": "id",
            "--approve-tool": "tool", "--anchor-dir": "dir"}
    while i < len(a):
        if a[i] not in keys or i + 1 >= len(a):
            raise ValueError("unknown or incomplete arg " + a[i])
        o[keys[a[i]]] = a[i + 1]
        if a[i] in ("--approve-tool", "--anchor-dir"):
            o["hook"] = True
        i += 2
    return o


def main(a, euid=None):
    euid = os.geteuid() if euid is None else euid
    try:
        o = parse(a)
        if o["cmd"] not in ("text", "accept") or not o["baseline"]:
            raise ValueError("usage: text|accept --baseline FILE [--id ID]")
        if o["hook"] and euid == 0:
            raise ValueError("test hooks refused as root")
        anchor = hashlib.sha256(read_baseline(o["baseline"])).hexdigest()
        txt = text_for(anchor)
        if o["cmd"] == "text":
            print(txt)
            return 0
        if not o["id"]:
            raise ValueError("accept needs --id")
        if euid != 0 and not o["hook"]:
            raise ValueError("accept must run as root")
        check_dir(o["dir"], not o["hook"])
        rc = subprocess.run([sys.executable, "-I", o["tool"], "check",
                             "--id", o["id"], "--text", txt, "--consume"],
                            stdin=subprocess.DEVNULL).returncode
        if rc != 0:
            print("claude-guard-approve-anchor: no approval for this anchor",
                  file=sys.stderr)
            return 1
        write_anchor(o["dir"], anchor, o["id"])
        print("anchor accepted: " + anchor)
        return 0
    except Exception as e:  # fail closed
        print("claude-guard-approve-anchor: %s" % e, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
