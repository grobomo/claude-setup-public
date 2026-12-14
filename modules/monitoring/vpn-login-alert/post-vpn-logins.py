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
Exit: 0 ok, 1 post failed, 2 config error, 3 snapshot missing/stale.
"""
import json, os, re, subprocess, sys, time
TAG = "[L4 vpn-login-alert]"  # #434: own speaker tag (board tag L4 vpn-login-alert)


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
        json.dump(peers, open(state, "w"))
        print("post-vpn-logins: first run, baseline saved (older logins not posted)")
        return 0
    old = json.load(open(state))

    logins = []
    for key, t in sorted(peers.items(), key=lambda kv: kv[1]):
        prev = old.get(key, 0)
        if t == 0 or t <= prev:
            continue
        name = names.get(key, key[:8] + "...")
        if prev == 0:
            logins.append(f"- {when(t)}: **{name}** connected (first handshake seen)")
        elif t - prev > away:
            h = (t - prev) / 3600
            logins.append(f"- {when(t)}: **{name}** connected (back after {h:.1f} h)")
    if logins:
        n = len(logins)
        body = (f"{TAG} @{repo.split('/')[0]} {n} VPN login{'s' if n > 1 else ''}. "
                "Not you or yours? Remove that key now.\n\n" + "\n".join(logins))
        say = os.environ.get("SAY", "")
        if say:  # outbox -> Updates bell (#169)
            r = subprocess.run([say, "say", "--as", TAG[1:-1], f"{repo}#{issue}", body],
                               capture_output=True, text=True, timeout=60)
        else:
            r = subprocess.run([gh, "api", f"repos/{repo}/issues/{issue}/comments",
                                "-f", "body=" + body], capture_output=True, text=True, timeout=60)
        if r.returncode != 0:
            print(f"post-vpn-logins: post failed, will retry: {r.stderr.strip()[:200]}",
                  file=sys.stderr)
            return 1
        print(f"post-vpn-logins: posted {n} login(s)")
    # keep peers that vanished from the snapshot (removed keys)
    old.update(peers)
    json.dump(old, open(state, "w"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
