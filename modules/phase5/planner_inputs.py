"""Inputs of the planner shadow tick (#2177, part of #1728; tick: #2166).

The tick reads PLANNER_FILED_CMD and PLANNER_WOULD_FILE. This file makes both:
  filed   -> tools/planner-filed-cards: the cards the OLD planner filed in the
             last 24 h, JSON [{"title", "created" epoch}]. Read only (gh GET).
  would   -> tools/planner-would-file: titles of the next cards the planner
             path would file, from the existing dry runs, no claude call (cost 0).
  check   -> `planner_inputs.py check`: if either env value is unset, write ONE
             hub journal row per day, class "invalid", so the phase5 gate
             (0 invalid over 24 h, ledger.gate) cannot read "skipped" as clean.

How a planner card is told apart: label P4 (tools/file-standing-card PRIO) AND
a body that starts "Plan: " (the template of both planner paths). A hand-filed
card has no P4 or another body start. An "[L4] Plan:" card starts "[L4]".
"""
import datetime
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
WINDOW = 24 * 3600
PLANNER_LABEL = "P4"
BODY_START = "Plan: "
REFILL = os.path.join(ROOT, "modules", "claude", "role-agents", "refill-backlog-from-plans.py")
STANDING = os.path.join(ROOT, "tools", "file-standing-card")


def is_planner_card(issue):
    labels = {(l.get("name") if isinstance(l, dict) else l) for l in issue.get("labels") or []}
    return PLANNER_LABEL in labels and (issue.get("body") or "").startswith(BODY_START)


def _epoch(iso):
    return int(datetime.datetime.strptime(iso, "%Y-%m-%dT%H:%M:%SZ")
               .replace(tzinfo=datetime.timezone.utc).timestamp())


def filed_cards(issues, now):
    """[{"title", "created"}] of planner cards created in the last 24 h."""
    out = []
    for i in issues:
        try:
            t = _epoch(i["createdAt"])
        except (KeyError, ValueError):
            continue
        if is_planner_card(i) and now - t <= WINDOW:
            out.append({"title": i.get("title", ""), "created": t})
    return out


def read_issues(repo):
    """Open and closed issues with label P4, newest 200. gh issue list is a GET."""
    r = subprocess.run(["gh", "issue", "list", "-R", repo, "--state", "all", "--label",
                        PLANNER_LABEL, "--limit", "200", "--json", "title,body,createdAt,labels"],
                       capture_output=True, text=True, timeout=120)
    if r.returncode:
        raise RuntimeError("gh issue list failed: %s" % r.stderr.strip()[:200])
    return json.loads(r.stdout or "[]")


def would_file(env=None):
    """Titles the planner path would file next, from its two dry runs.
    The refill run uses a COPY of the planner backlog in a temp dir (and a temp
    state dir), so nothing real is written."""
    env = dict(os.environ if env is None else env)
    titles = []
    tmp = tempfile.mkdtemp(prefix="planner-would-")
    try:
        real = env.get("PLANNER_BACKLOG") or os.path.join(
            env.get("STATE_DIR") or os.path.join(
                env.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
                "claude-setup"), "backlog-planner.md")
        copy = os.path.join(tmp, "backlog-planner.md")
        before = ""
        if os.path.exists(real):
            shutil.copy(real, copy)
            before = open(copy, encoding="utf-8").read()
        e = dict(env, PLANNER_BACKLOG=copy, STATE_DIR=os.path.join(tmp, "state"))
        subprocess.run([sys.executable, "-I", REFILL, "--apply", "--starved"], env=e,
                       capture_output=True, text=True, timeout=120)
        after = open(copy, encoding="utf-8").read() if os.path.exists(copy) else ""
        titles += re.findall(r"(?m)^- title: (.+)$", after[len(before):] if after.startswith(before) else after)
        r = subprocess.run([sys.executable, "-I", STANDING], env=env,
                           capture_output=True, text=True, timeout=120)
        m = re.match(r"would file \S+: (.+)", r.stdout)
        if m and m.group(1) not in titles:
            titles.append(m.group(1))
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    return titles


def missing_inputs(env):
    return [k for k in ("PLANNER_FILED_CMD", "PLANNER_WOULD_FILE") if not env.get(k)]


def skip_post(hub, missing, now):
    """One row a day: class invalid, so the gate stays closed while inputs are missing."""
    day = datetime.datetime.fromtimestamp(now, datetime.timezone.utc).strftime("%Y%m%d")
    sys.path.insert(0, HERE)
    spec = importlib.util.spec_from_file_location("ledger", os.path.join(HERE, "ledger.py"))
    ledger = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ledger)
    r = ledger.row("builds", "plan-input-missing:" + ",".join(missing), None,
                   {"kind": "skip", "valid": False}, now)
    st, _ = hub.post("/journal", ledger.to_journal(r), key="shadow-planner-skip-" + day)
    if st not in (200, 201):
        raise RuntimeError("hub refused the skip row: %s" % st)
    return r


def main(argv, env=None, hub=None, now=None):
    import time
    env = os.environ if env is None else env
    now = int(now or time.time())
    cmd = argv[0] if argv else ""
    if cmd == "filed":
        repo = env.get("PLANNER_REPO") or _board_repo()
        fx = env.get("PLANNER_ISSUES_JSON")  # tests: a fixture instead of gh
        issues = json.load(open(fx)) if fx else read_issues(repo)
        print(json.dumps(filed_cards(issues, now)))
        return 0
    if cmd == "would":
        out = argv[1] if len(argv) > 1 else env.get("PLANNER_WOULD_FILE")
        if not out:
            print("planner-would-file: give an output file or set PLANNER_WOULD_FILE", file=sys.stderr)
            return 2
        titles = would_file(env)
        tmp = out + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(titles, f)
        os.replace(tmp, out)
        print("planner would-file: %d titles" % len(titles))
        return 0
    if cmd == "check":
        miss = missing_inputs(env)
        if not miss:
            return 0
        print("planner tick: no input (%s unset): journal row class invalid" % ",".join(miss))
        if env.get("HUB_SOCKET"):
            hub = hub or _hub(env["HUB_SOCKET"])
            skip_post(hub, miss, now)
        return 0
    print("usage: planner_inputs.py filed | would [FILE] | check", file=sys.stderr)
    return 2


def _hub(sock):
    s = importlib.util.spec_from_file_location("replies_live", os.path.join(HERE, "replies_live.py"))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m.HubClient(sock, token="planner-shadow")


def _board_repo():
    s = importlib.util.spec_from_file_location("board_repo", os.path.join(ROOT, "tools", "board_repo.py"))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m.board_repo()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
