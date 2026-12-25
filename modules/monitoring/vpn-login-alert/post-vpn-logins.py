#!/usr/bin/env python3
"""post-vpn-logins.py: post new WireGuard (VPN) logins to a GitHub issue.

WireGuard keeps no connect log, so "login" means a handshake. Run by a
1-minute user timer (#169, wiki/plans/vpn-login-alert.md). Reads the
root-written snapshot of `wg show IF latest-handshakes` (KEY<TAB>UNIX
lines), compares with saved state, and posts ONE comment per run when
a peer handshakes for the first time or after more than AWAY seconds
without one. State moves only after a successful post, so a GitHub
outage delays alerts but never loses one. First run: baseline only.

Config (env, from ~/.config/claude-setup/vpn-login-alert.env):
  ALERT_REPO   OWNER/REPO of the PRIVATE repo
  ALERT_ISSUE  issue number to comment on
  SNAPSHOT     default /run/wg-handshakes/latest
  NAMES        KEY NAME lines (default ~/.config/claude-setup/vpn-peer-names)
  STATE        default ~/.local/state/claude-setup/vpn-login-state.json
  VPN_AWAY_SEC default 3600; STALE_SEC default 300; GH default gh
  SAY          secretary path: post through its outbox (`say`), so
               the todo app's Updates bell shows it (#169). Empty:
               post directly with `gh api` (no bell).
State (#1095): saved atomically (tmp + fsync + rename). An empty or
unparsable state file is kept as STATE.bad, every peer counts as last
seen at the file's mtime, and the post says "VPN state was unreadable;
rebuilt". A failed save (disk full) keeps the old state, exit 1.
Exit: 0 ok, 1 post failed, 2 config error, 3 snapshot missing/stale.
"""
import json, os, re, subprocess, sys, time
VOICE = "L4 service"  # #2165: fixed machine text; the claim gate exempts this voice (#1607)
TAG = "[L4 vpn-login-alert]"  # #434: own speaker tag (board tag L4 vpn-login-alert)


def write_atomic(path, text):
    """#1095: write NAME.tmp in the same dir, fsync, rename over NAME.
    A full disk makes the write fail BEFORE the rename, so the old file
    stays whole (open(path, "w") truncated it first)."""
    tmp = path + ".tmp"
    try:
        with open(tmp, "w") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    except OSError:
        try:
            os.remove(tmp)
        except OSError:
            pass
        raise


def load_state(path):
    """(state dict, note). Unreadable state (empty, bad JSON, not an
    object): treat every peer as last seen at the file's mtime, so only
    logins after the last good write post (#1095). main() moves the file
    to PATH.bad only after the post worked, so a failed post retries."""
    try:
        old = json.load(open(path))
        if isinstance(old, dict):
            return old, None
        raise ValueError("not a JSON object")
    except (ValueError, OSError) as e:
        print(f"post-vpn-logins: state unreadable ({e}); will keep it as {path}.bad "
              "and rebuild", file=sys.stderr)
        try:
            mtime = int(os.stat(path).st_mtime)
        except OSError:
            mtime = int(time.time())
        return {"__rebuilt_at": mtime}, "VPN state was unreadable; rebuilt"


def keep_bad_copy(path):
    """Hard-link PATH to PATH.bad; PATH itself stays in place, so if the
    write that follows fails, the next run still sees the bad file and
    rebuilds from its mtime instead of silently baselining (#1095)."""
    tmp = path + ".bad.tmp"
    try:
        os.remove(tmp)
    except OSError:
        pass
    os.link(path, tmp)
    os.replace(tmp, path + ".bad")  # replaces an older .bad too


def read_snapshot(path):
    peers = {}
    for line in open(path).read().splitlines():
        parts = line.split()
        if len(parts) == 2 and parts[1].isdigit():
            peers[parts[0]] = int(parts[1])
    return peers


def read_names(path):
    names = {}
    if os.path.exists(path):
        for line in open(path).read().splitlines():
            parts = line.split()
            if len(parts) >= 2 and not line.startswith("#"):
                names[parts[0]] = parts[1]
    return names


def master_log(kind, level, subject, msg):
    """#2926: one master-log line, part login (pattern: activity_scan.py).
    Best effort: a missing or failing writer changes nothing, not even the
    exit code. Subject is a peer label, never a key or IP. No rules file."""
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "..", "..",
        "tools", "master-log")
    try:
        subprocess.run([cmd, "add", "login", kind, str(level), subject,
                        msg[:200]], stdin=subprocess.DEVNULL,
                       stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=20)
    except Exception:  # noqa: BLE001 -- logging is best effort
        pass


def when(t):
    return time.strftime("%Y-%m-%d %H:%M %Z", time.localtime(t))


def main():
    env = os.environ.get
    repo, issue = env("ALERT_REPO", ""), env("ALERT_ISSUE", "")
    if not re.fullmatch(r"[\w.-]+/[\w.-]+", repo) or not issue.isdigit():
        print("post-vpn-logins: set ALERT_REPO=OWNER/REPO and ALERT_ISSUE=N "
              "(~/.config/claude-setup/vpn-login-alert.env)", file=sys.stderr)
        return 2
    snap = env("SNAPSHOT") or "/run/wg-handshakes/latest"
    names = read_names(env("NAMES") or os.path.expanduser(
        "~/.config/claude-setup/vpn-peer-names"))
    state = env("STATE") or os.path.expanduser(
        "~/.local/state/claude-setup/vpn-login-state.json")
    away, stale = int(env("VPN_AWAY_SEC") or 3600), int(env("STALE_SEC") or 300)
    gh = env("GH", "gh")

    try:
        age = time.time() - os.stat(snap).st_mtime
        peers = read_snapshot(snap)
    except OSError as e:
        print(f"post-vpn-logins: no snapshot ({e}); is wg-handshakes-snapshot.timer on?",
              file=sys.stderr)
        return 3
    if age > stale:
        print(f"post-vpn-logins: snapshot is {int(age)} s old (limit {stale}); "
              "is wg-handshakes-snapshot.timer on?", file=sys.stderr)
        return 3

    os.makedirs(os.path.dirname(state), exist_ok=True)
    if not os.path.exists(state):
        write_atomic(state, json.dumps(peers))
        print("post-vpn-logins: first run, baseline saved (older logins not posted)")
        return 0
    old, note = load_state(state)
    rebuilt = note is not None  # every peer's last time = file mtime (cap)
    cap = old.pop("__rebuilt_at", 0)

    logins, labels = [], []
    for key, t in sorted(peers.items(), key=lambda kv: kv[1]):
        prev = cap if rebuilt else old.get(key, 0)
        if t == 0 or t <= prev:
            continue
        name = names.get(key, key[:8] + "...")
        if rebuilt:  # after the last good write: always post
            logins.append(f"- {when(t)}: **{name}** connected (state was rebuilt)")
        elif prev == 0:
            logins.append(f"- {when(t)}: **{name}** connected (first handshake seen)")
        elif t - prev > away:
            h = (t - prev) / 3600
            logins.append(f"- {when(t)}: **{name}** connected (back after {h:.1f} h)")
        if len(logins) > len(labels):  # this peer logged in (#2926)
            labels.append(names.get(key, "unnamed-peer"))  # never a key
    if logins or note:
        n = len(logins)
        head = f"{note}. " if note else ""
        if logins:
            head += (f"@{repo.split('/')[0]} {n} VPN login{'s' if n > 1 else ''}. "
                     "Not you or yours? Remove that key now.\n\n")
        body = f"{TAG} {head}" + "\n".join(logins)
        say = os.environ.get("SAY", "")
        if say:  # outbox -> Updates bell (#169)
            r = subprocess.run([say, "say", "--as", VOICE, f"{repo}#{issue}", body],
                               capture_output=True, text=True, timeout=60)
        else:
            r = subprocess.run([gh, "api", f"repos/{repo}/issues/{issue}/comments",
                                "-f", "body=" + body], capture_output=True, text=True, timeout=60)
        if r.returncode != 0:
            print(f"post-vpn-logins: post failed, will retry: {r.stderr.strip()[:200]}",
                  file=sys.stderr)
            if logins:
                master_log("login.post_failed", 1, "vpn-login-post",
                           f"{len(logins)} VPN login alert(s) not posted; will retry")
            return 1
        for lab in labels:
            master_log("login.vpn", 1, lab, "VPN login posted")
        print(f"post-vpn-logins: posted {n} login(s)" + (" and the rebuild note" if note else ""))
    # keep peers that vanished from the snapshot (removed keys)
    old.update(peers)
    try:
        if rebuilt:  # only now: a failed post above retries from the same bad file
            keep_bad_copy(state)
        write_atomic(state, json.dumps(old))
    except OSError as e:  # e.g. ENOSPC: old state stays whole, retry next run
        print(f"post-vpn-logins: cannot save state ({e}); old state kept", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
