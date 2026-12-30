#!/usr/bin/env python3
"""deny-pipeline-actions.py - Claude Code PreToolUse hook (Bash), manager (#1597, #1751).

The manager session must not do the pipeline's own jobs by hand
(plan wiki/plans/pipeline-rebuild-1420.md step B6, #1420 item 4285:
rules a hook enforces, not rules the manager must remember). Refused:
  tools/hand-merge-pr ...      gh pr merge ...
  gh api .../pulls/N/merge     tools/board add ... --label worker-ok
also behind wrappers (tools/keep-output, timeout, env, nice, xargs,
sudo -u X ...). The router and the merge sweep do these; they run
outside this hook.

Also refused (#4359, #4298): a speaker switch. A command that sets
SECRETARY_SPEAKER (any value, also env/export) or runs tools/secretary
say/done with --as router or --as service would skip the chat-item and
pin-word checks meant for the manager's own replies. Post as the
manager. No break-glass for it. Tools that set the variable inside
(route-merge-green-prs) run outside this hook and keep working.

tools/approve-pr N REASON is allowed (#1751): it is the manager's way
to give the "Manager: OK" that the sweep needs for a tier S or
manager-branch PR; it never merges. A reason is required (the log line
says why) and --over-changes stays denied. Each allowed call appends
"time | command" to STATE_DIR/approve-pr.log; if that cannot be
written the call is denied.

Break-glass: a flag file BREAK_GLASS_FILE (default
STATE_DIR/break-glass-pipeline, STATE_DIR default
~/.local/state/claude-setup) with two lines
    reason: WHY (not empty)
    expires: ISO 8601 time with zone, or epoch seconds
lets the command run while now < expires. An expiry more than
MAX_HOURS ahead, a missing reason or an unreadable file counts as no
flag. Every allowed use appends one line to STATE_DIR/break-glass.log
(when, reason, expiry, command up to 200 chars). If that log cannot be
written the command is denied (no unlogged use).

Workers do not run install-continuous-work.sh: they never get this hook.
Quoted strings and heredoc bodies are data (shell_text of
block-sudo-probes.py), so `echo "gh pr merge"` is allowed.

Input: hook JSON on stdin. Exit 2 = deny (stderr shown to Claude), 0 =
allow. Unreadable hook input allows. Once a pipeline action is found,
any error denies (fail closed).
"""
import importlib.util
import json
import os
import re
import sys
import time
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.realpath(__file__))
MAX_HOURS = 4
SEGMENT = re.compile(r"&&|\|\||[;|&\n]")
# Words that run the next command: skipped (with their options) so the
# real command is found (#1751). value-taking options: next word is data.
WRAPPERS = {"keep-output", "timeout", "env", "nice", "ionice", "xargs",
            "sudo", "doas", "command", "exec", "time", "nohup", "setsid",
            "stdbuf", "chronic", "flock", "unbuffer", "builtin"}
WRAP_ARG_OPTS = {"-u", "-g", "-n", "-c", "-s", "-i", "-I", "-L", "-P",
                 "-C", "-D", "-U", "-o", "-e", "-S", "--user", "--group"}
INTERPRETERS = {"python", "python3", "bash", "sh"}
GH_REPO = re.compile(r"-R|--repo")
APPROVE = "tools/approve-pr"
# approve-pr N [--head HEX] REASON: a number, then a reason that is
# not an option
APPROVE_OK = re.compile(
    r"approve-pr\s+\d+\s+(?:--head\s+[0-9a-fA-F]{7,40}\s+)?(?:[\"'][^\"'\s]|[^\s\"'-])")
REST_MERGE = re.compile(r"\bgh\b.*\bapi\b.*\bpulls?/[^\s/]+/merge")
SPEAKER_ENV = re.compile(r"\bSECRETARY_SPEAKER=")
SPEAKER_AS = re.compile(r"--as(?:\s+|=)[\"']?(?:router|service)\b")
SPEAKER = "speaker switch"
WORKER_OK = re.compile(r"--label[=\s]+[\"']?worker-ok\b")


def command_words(seg):
    """Words of one segment from the real command on: drops ( , VAR=x,
    wrappers with their options, and an interpreter with its flags."""
    w = seg.replace("(", " ").split()
    i = 0
    while i < len(w):
        base = w[i].rsplit("/", 1)[-1]
        if re.match(r"\w+=", w[i]):
            i += 1
        elif base in WRAPPERS:
            i += 1
            while i < len(w) and (w[i].startswith("-") or re.fullmatch(
                    r"\d+(?:\.\d+)?[smhd]?", w[i]) or re.match(r"\w+=", w[i])):
                i += 2 if w[i] in WRAP_ARG_OPTS else 1
        elif base in INTERPRETERS:
            i += 1
            while i < len(w) and w[i].startswith("-"):
                i += 1
        else:
            break
    return w[i:]


def shell_text(command):
    p = os.path.join(HERE, "block-sudo-probes.py")
    spec = importlib.util.spec_from_file_location("bsp", p)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.shell_text(command)


def hits(command):
    """Names of the pipeline actions in command, in order."""
    text = shell_text(command).replace("$(", ";").replace("`", ";")
    found = []
    for seg in SEGMENT.split(text):
        if SPEAKER_ENV.search(seg):
            found.append(SPEAKER)
        w = command_words(seg)
        if not w:
            continue
        cmd = w[0].rsplit("/", 1)[-1]
        rest = w[1:]
        if cmd == "hand-merge-pr":
            found.append("tools/hand-merge-pr")
        elif cmd == "approve-pr":
            found.append(APPROVE)
        elif cmd == "secretary" and rest[:1] in (["say"], ["done"]) \
                and SPEAKER_AS.search(command):
            found.append(SPEAKER)
        elif cmd == "gh":
            while rest and GH_REPO.fullmatch(rest[0].split("=")[0]):
                rest = rest[1 if "=" in rest[0] else 2:]
            if rest[:2] == ["pr", "merge"]:
                found.append("gh pr merge")
            elif rest[:1] == ["api"] and REST_MERGE.search(command):
                found.append("gh api pulls/N/merge")
        elif cmd == "board" and rest[:1] == ["add"]:
            # quotes are blanked in text: read the label from the raw command
            if WORKER_OK.search(command):
                found.append("tools/board add --label worker-ok")
    return found


def hit(command):
    """First denied pipeline action in command, or None. approve-pr
    counts only without a reason (#1751)."""
    for name in hits(command):
        if name != APPROVE:
            return name
    if APPROVE in hits(command) and not approve_ok(command):
        return APPROVE
    return None


def approve_ok(command):
    n = len(re.findall(r"approve-pr(?:\s|$)", command))
    return n == len(APPROVE_OK.findall(command)) and n > 0 \
        and "--over-changes" not in command


def state_dir():
    return os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup")


def flag_path():
    return os.environ.get("BREAK_GLASS_FILE") or os.path.join(
        state_dir(), "break-glass-pipeline")


def read_flag(now):
    """(reason, expires) of a valid flag, else (None, why)."""
    try:
        with open(flag_path(), encoding="utf-8") as f:
            lines = f.read().splitlines()
    except (OSError, UnicodeDecodeError):
        return None, "no flag file"
    kv = {}
    for ln in lines:
        k, sep, v = ln.partition(":")
        if sep and k.strip().lower() in ("reason", "expires"):
            kv.setdefault(k.strip().lower(), v.strip())
    reason, raw = kv.get("reason", ""), kv.get("expires", "")
    if not reason:
        return None, "flag has no reason"
    try:
        exp = float(raw) if re.fullmatch(r"\d+(?:\.\d+)?", raw) else _iso(raw)
    except ValueError:
        return None, "flag has no readable expires"
    if exp <= now:
        return None, "flag expired"
    if exp > now + MAX_HOURS * 3600:
        return None, f"flag expires more than {MAX_HOURS} h ahead"
    return (reason, exp), ""


def _iso(raw):
    d = datetime.fromisoformat(raw.replace("Z", "+00:00"))
    if d.tzinfo is None:
        raise ValueError("no time zone")
    return d.timestamp()


def log_use(now, reason, exp, action, command):
    cmd = " ".join(command.split())[:200]
    stamp = datetime.fromtimestamp(now, timezone.utc).strftime(
        "%Y-%m-%dT%H:%M:%SZ")
    line = (f"{stamp} break-glass used: {action} | reason: {reason} | "
            f"expires: {datetime.fromtimestamp(exp, timezone.utc):%Y-%m-%dT%H:%M:%SZ}"
            f" | {cmd}\n")
    os.makedirs(state_dir(), exist_ok=True)
    with open(os.path.join(state_dir(), "break-glass.log"), "a",
              encoding="utf-8") as f:
        f.write(line)


def log_approve(now, command):
    """One line per allowed approve-pr call: when, command (#1751)."""
    stamp = datetime.fromtimestamp(now, timezone.utc).strftime(
        "%Y-%m-%dT%H:%M:%SZ")
    os.makedirs(state_dir(), exist_ok=True)
    with open(os.path.join(state_dir(), "approve-pr.log"), "a",
              encoding="utf-8") as f:
        f.write(f"{stamp} approve-pr allowed | "
                f"{' '.join(command.split())[:200]}\n")


def decide(command, now):
    """(exit code, stderr message)."""
    action = hit(command)
    if action is None:
        if APPROVE in hits(command):
            try:
                log_approve(now, command)
            except Exception as e:  # no unlogged approve
                return 2, f"#1751: approve-pr log not writable ({e})"
        return 0, ""
    if action == SPEAKER:
        return 2, ("#4359: a speaker switch (SECRETARY_SPEAKER or "
                   "secretary --as router/service) skips checks meant "
                   "for manager replies (#4298). Post as the manager.")
    try:
        flag, why = read_flag(now)
        if flag:
            log_use(now, flag[0], flag[1], action, command)
            return 0, ""
    except Exception as e:  # fail closed once an action is found
        why = f"error: {e}"
    return 2, (f"#1597: {action} is a pipeline action; the router and the "
               f"merge sweep do it, not the manager ({why}). Break-glass: "
               f"write {flag_path()} with 'reason: WHY' and 'expires: "
               f"TIME' (at most {MAX_HOURS} h ahead); each use is logged.")


def main():
    try:
        data = json.load(sys.stdin)
        cmd = (data.get("tool_input") or {}).get("command", "")
        if not isinstance(cmd, str):
            return 0
    except Exception:
        return 0
    rc, msg = decide(cmd, time.time())
    if msg:
        print(msg, file=sys.stderr)
    return rc


if __name__ == "__main__":
    sys.exit(main())
