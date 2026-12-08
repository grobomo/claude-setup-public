#!/usr/bin/env python3
"""post-ssh-logins.py: post every successful SSH login to a GitHub issue.

Run by a 1-minute user timer. Reads sshd's journal lines since a saved
cursor (a bookmark into the journal), and for each "Accepted ..." line
posts ONE comment per run (several logins are batched) to an issue in a
PRIVATE repo, @mentioning the owner (a push only if the token is not
the owner's own account: GitHub skips your own activity).
Failed and invalid attempts are ignored (bots try all day; the daily
digest counts them). Password logins get a loud warning: with key-only
login on they should never happen.

The cursor moves only after a successful post, so a GitHub outage
delays alerts but never loses one. First run: saves the current end of
the journal as the start (no flood of old logins).

Config (env, from ~/.config/claude-setup/ssh-login-alert.env):
  ALERT_REPO   OWNER/REPO of the PRIVATE repo (IPs go there)
  ALERT_ISSUE  issue number to comment on
  STATE        cursor file (default ~/.local/state/claude-setup/ssh-login-cursor)
  JOURNALCTL, GH  programs (default journalctl, gh; tests use fakes)
Exit: 0 ok, 1 post failed (retried next run), 2 config error.
"""
import json, os, re, subprocess, sys, time

ACCEPTED = re.compile(r"^Accepted (\S+) for (\S+) from (\S+) port (\d+)(?: \S+)?(?:: (.*))?$")


def journal(jctl, args):
    r = subprocess.run([jctl, "-u", "sshd", "-o", "json", "--no-pager"] + args,
                       capture_output=True, text=True, timeout=60)
    out = []
    for line in r.stdout.splitlines():
        try:
            out.append(json.loads(line))
        except ValueError:
            continue
    return out


def when(e):
    try:
        t = int(e.get("__REALTIME_TIMESTAMP", "0")) / 1e6
    except ValueError:
        return "?"
    return time.strftime("%Y-%m-%d %H:%M %Z", time.localtime(t))


def describe(e):
    m = ACCEPTED.match(e.get("MESSAGE") if isinstance(e.get("MESSAGE"), str) else "")
    if not m:
        return None
    method, user, ip, port, key = m.groups()
    s = f"- {when(e)}: **{user}** from {ip} ({method}"
    s += f", key {key})" if key else ")"
    if method == "password":
        s += " -- PASSWORD login: key-only login should forbid this. Check sshd now."
    return s


def main():
    repo, issue = os.environ.get("ALERT_REPO", ""), os.environ.get("ALERT_ISSUE", "")
    if not re.fullmatch(r"[\w.-]+/[\w.-]+", repo) or not issue.isdigit():
        print("post-ssh-logins: set ALERT_REPO=OWNER/REPO and ALERT_ISSUE=N "
              "(~/.config/claude-setup/ssh-login-alert.env)", file=sys.stderr)
        return 2
    state = os.environ.get("STATE") or os.path.expanduser(
        "~/.local/state/claude-setup/ssh-login-cursor")
    jctl, gh = os.environ.get("JOURNALCTL", "journalctl"), os.environ.get("GH", "gh")
    os.makedirs(os.path.dirname(state), exist_ok=True)

    cursor = open(state).read().strip() if os.path.exists(state) else ""
    if not cursor:
        last = journal(jctl, ["-n", "1"])
        if last:
            open(state, "w").write(last[-1]["__CURSOR"])
        print("post-ssh-logins: first run, baseline saved (older logins not posted)")
        return 0

    entries = journal(jctl, ["--after-cursor=" + cursor])
    if not entries:
        return 0
    logins = [d for d in (describe(e) for e in entries) if d]
    if logins:
        n = len(logins)
        body = (f"[claude] @{repo.split('/')[0]} {n} SSH login{'s' if n > 1 else ''} "
                "on the server. Not you? Treat it as a break-in.\n\n" + "\n".join(logins))
        r = subprocess.run([gh, "api", f"repos/{repo}/issues/{issue}/comments",
                            "-f", "body=" + body], capture_output=True, text=True, timeout=60)
        if r.returncode != 0:
            print(f"post-ssh-logins: post failed, will retry: {r.stderr.strip()[:200]}",
                  file=sys.stderr)
            return 1
        print(f"post-ssh-logins: posted {n} login(s)")
    open(state, "w").write(entries[-1]["__CURSOR"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
