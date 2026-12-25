#!/usr/bin/env python3
"""post-security-digest.py: post a daily security summary to a GitHub issue.

Run once a day by a user timer. Reads the last 24 h of sshd and sudo
journal lines and posts ONE comment to an issue in a PRIVATE repo:
successful SSH logins (grouped), failed attempts (count, top source IPs),
password logins (should be 0 with key-only login), sudo commands, and
sudo password failures, root commands from the audit log (key
rootcmd: catches root shells that sudo's log does not), and reads of
token files by anyone but Claude (key tokenread, made by
modules/monitoring/token-inventory/make-token-audit-rules.py; 0 is
normal). The copy lives off the server, out of reach of
someone who later gets root and wipes the local logs.

A quiet day still posts ("0"), so a missing digest means the digest is
broken, not that all is well.

Config (env, from ~/.config/claude-setup/security-digest.env):
  DIGEST_REPO   OWNER/REPO of the PRIVATE repo (IPs go there)
  DIGEST_ISSUE  issue number to comment on
  JOURNALCTL, GH, AUSEARCH  programs (defaults journalctl, gh,
                /usr/sbin/ausearch: not on a user's PATH; tests use fakes)
Master log (#2977, part of #1728): one line to tools/master-log
(part security-digest): digest.posted level 1 after a post (the rules file
modules/pain/master-log-rules/security-digest.json drops it, lesson 2939; the
message says "quiet day" when nothing happened), digest.failed level 2 when the
post fails or an audit log cannot be read. Best effort: a failing
master-log changes nothing. Env MASTER_LOG_CMD replaces the command.
Exit: 0 posted, 1 post failed, 2 config error.
"""
import collections, json, os, re, subprocess, sys, tempfile, time
TAG = "[L4 security-digest]"  # #434: own speaker tag (board tag L4 security-digest)

ACCEPTED = re.compile(r"^Accepted (\S+) for (\S+) from (\S+) port \d+")
INVALID = re.compile(r"^Invalid user \S* ?from (\S+) port \d+")
FAILED = re.compile(r"^Failed \S+ for (?:invalid user )?\S+ from (\S+) port \d+")
SUDO_CMD = re.compile(r"^\s*(\S+) : .*?COMMAND=(.*)$")
MAX_LIST = 15


def entries(jctl):
    """Stream journal lines one at a time (#361): the 24 h of sshd bot
    noise used to be read into memory whole (1.9 GB peak, OOM kill)."""
    with subprocess.Popen([jctl, "_SYSTEMD_UNIT=sshd.service", "+", "_COMM=sudo",
                           "--since", "-24h", "-o", "json", "--no-pager",
                           "--output-fields=MESSAGE,SYSLOG_IDENTIFIER"],
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                          text=True, errors="replace") as p:
        deadline = time.time() + 300
        for line in p.stdout:
            if time.time() > deadline:
                p.kill()
                break
            try:
                d = json.loads(line)
            except ValueError:
                continue
            if isinstance(d.get("MESSAGE"), str):
                yield d


EVENT = re.compile(r"^type=(\S+) msg=audit\(([^)]+)\)")
EXE = re.compile(r'^type=SYSCALL .*? exe="([^"]+)"')


def audit_hits(ausearch, key):
    """(count, Counter of programs) for one audit key, last 24 h; None if
    the log cannot be read ("could not check" is not "0", lesson 35).
    Streamed line by line, one event in memory at a time (#361)."""
    start = time.strftime("%x %T", time.localtime(time.time() - 86400)).split()
    exes = collections.Counter()
    with tempfile.TemporaryFile("w+") as err:
        try:
            p = subprocess.Popen([ausearch, "-k", key, "-ts", *start],
                                 stdout=subprocess.PIPE, stderr=err, text=True,
                                 errors="replace", env=dict(os.environ, LC_ALL="C"))
        except OSError:
            return None
        with p:
            ev, exe, rule = None, None, False

            def flush():
                # an audit rule being loaded (auditctl at boot or auditd
                # restart) is a CONFIG_CHANGE event, not a use of the
                # file: skip it (#99)
                if exe and not rule:
                    exes[exe] += 1

            deadline = time.time() + 300
            for line in p.stdout:
                if time.time() > deadline:
                    p.kill()
                    return None
                m = EVENT.match(line)
                if not m:
                    continue
                if m.group(2) != ev:
                    flush()
                    ev, exe, rule = m.group(2), None, False
                if m.group(1) == "CONFIG_CHANGE":
                    rule = True
                x = EXE.match(line)
                if x and exe is None:
                    exe = x.group(1)
            flush()
        err.seek(0)
        stderr = err.read(4096)
    if "<no matches>" in stderr:
        return 0, collections.Counter()
    if p.returncode != 0:
        return None
    return sum(exes.values()), exes


def digest(items, roots=None, tokens=None):
    logins, fails, sudo, sudo_n, sudo_fail = collections.Counter(), collections.Counter(), [], 0, 0
    passwords = 0
    for d in items:
        m, ident = d["MESSAGE"], d.get("SYSLOG_IDENTIFIER", "")
        if ident == "sudo":
            c = SUDO_CMD.match(m)
            if c:
                sudo_n += 1
                if len(sudo) < MAX_LIST:
                    sudo.append(f"{c.group(1)}: {c.group(2)[:120]}")
            elif "authentication failure" in m:
                sudo_fail += 1
            continue
        a = ACCEPTED.match(m)
        if a:
            method, user, ip = a.groups()
            logins[f"{user} from {ip} ({method})"] += 1
            passwords += method == "password"
            continue
        f = INVALID.match(m) or FAILED.match(m)
        if f:
            fails[f.group(1)] += 1
    out = [f"- SSH logins: {sum(logins.values())}"]
    out += [f"  - {k} x{n}" for k, n in logins.most_common(MAX_LIST)]
    out.append(f"- Password logins: {passwords}" + (
        " -- key-only login should forbid this. Check sshd now." if passwords else ""))
    out.append(f"- Failed SSH attempts: {sum(fails.values())} from {len(fails)} IPs"
               + (" (bots; top 5:)" if fails else ""))
    out += [f"  - {ip}: {n}" for ip, n in fails.most_common(5)]
    out.append(f"- sudo commands: {sudo_n}")
    out += [f"  - {s}" for s in sudo]
    if sudo_n > MAX_LIST:
        out.append(f"  - (+{sudo_n - MAX_LIST} more: journalctl _COMM=sudo --since -24h)")
    out.append(f"- sudo password failures: {sudo_fail}")
    if roots is None:
        out.append("- root commands (audit): could not read the audit log "
                   "(is this user in auditd's log_group?)")
    else:
        out.append(f"- root commands (audit, by logged-in users): {roots[0]}"
                   + (", top programs:" if roots[0] else ""))
        out += [f"  - {e}: {n}" for e, n in roots[1].most_common(5)]
    if tokens is None:
        out.append("- token reads by others (audit): could not read the audit log")
    else:
        out.append(f"- token reads by others (audit): {tokens[0]}"
                   + (" -- 0 is normal; check: ausearch -k tokenread -i"
                      ", top programs:" if tokens[0] else ""))
        out += [f"  - {e}: {n}" for e, n in tokens[1].most_common(5)]
    return out


def master_log(kind, level, msg):
    """#2977: best effort, any failure is swallowed (like #2922)."""
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "..", "..",
        "tools", "master-log")
    try:
        subprocess.run([cmd, "add", "security-digest", kind, str(level),
                        "digest", msg[:200]], stdin=subprocess.DEVNULL,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                       timeout=20)
    except Exception:  # noqa: BLE001 -- logging is best effort
        pass


def main():
    repo, issue = os.environ.get("DIGEST_REPO", ""), os.environ.get("DIGEST_ISSUE", "")
    if not re.fullmatch(r"[\w.-]+/[\w.-]+", repo) or not issue.isdigit():
        print("post-security-digest: set DIGEST_REPO=OWNER/REPO and DIGEST_ISSUE=N "
              "(~/.config/claude-setup/security-digest.env)", file=sys.stderr)
        return 2
    jctl, gh = os.environ.get("JOURNALCTL", "journalctl"), os.environ.get("GH", "gh")
    aus = os.environ.get("AUSEARCH", "/usr/sbin/ausearch")
    now = time.strftime("%Y-%m-%d %H:%M %Z")
    roots, tokens = audit_hits(aus, "rootcmd"), audit_hits(aus, "tokenread")
    lines = digest(entries(jctl), roots, tokens)
    body = f"{TAG} Security digest, 24 h to {now}\n\n" + "\n".join(lines)
    unread = [n for n, v in (("rootcmd", roots), ("tokenread", tokens)) if v is None]
    r = subprocess.run([gh, "api", f"repos/{repo}/issues/{issue}/comments",
                        "-f", "body=" + body], capture_output=True, text=True, timeout=60)
    if r.returncode != 0:
        print(f"post-security-digest: post failed: {r.stderr.strip()[:200]}", file=sys.stderr)
        master_log("digest.failed", 2, f"post failed, exit code {r.returncode}")
        return 1
    if unread:
        master_log("digest.failed", 2, "could not read the audit log: " + ", ".join(unread))
    quiet = all(re.search(r": 0(?: |$)", ln) for ln in lines if ln.startswith("- ")
                and "Password" not in ln) and not unread
    master_log("digest.posted", 1, "posted, quiet day" if quiet else "posted")
    print("post-security-digest: posted")
    return 0


if __name__ == "__main__":
    sys.exit(main())
