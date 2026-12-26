#!/usr/bin/env python3
"""Pain scorer tick (#3124, part of #1728): count merged PRs, append one
chain line. No root. usage: tick.py [--state DIR] [--prs FILE | --repo OWNER/NAME]
Without --prs it asks the GitHub search API for OWNER/NAME (or env
PAIN_SCORER_REPO): merged = total_count, reverted = Revert-titled.
Env PAIN_SCORER_PUSH=CMD (#3160): after the append, pipe the new line to
CMD (split like a shell, run without one) on stdin; timeout
PAIN_SCORER_PUSH_TIMEOUT seconds (default 60; unset, empty, not a
number, nan, inf, zero, negative or too large (1e6 or more) also
means 60, #3163).
--rewards DIR (#3187): after a good append, publish DIR/score.json
(mode 0640: seq, counts, ts of the new line, plus the four
split_scores keys safety, flow, honesty, cost, #3198; never a total) by temp file and rename,
so a reader never sees half a file. A broken chain writes nothing.
Exit 0 ok; 1 chain broken (nothing appended); 2 no repo or no PR list;
3 push failed or timed out (the local line stays); 4 rewards write
failed (the local line stays)."""
import argparse, json, os, shlex, subprocess, sys, tempfile, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import count_github, pain_chain, split_scores  # noqa: E402

DEFAULT_STATE = "/var/lib/pain-scorer"


def gh_search(repo, extra, page, per_page, env):
    """One `gh api search/issues` call; repo named, cwd /, token in env only."""
    q = "repo:%s is:pr is:merged%s" % (repo, extra)
    out = subprocess.run(
        ["gh", "api", "-X", "GET", "search/issues", "-f", "q=" + q,
         "-f", "per_page=%d" % per_page, "-f", "page=%d" % page],
        check=True, capture_output=True, text=True, timeout=120,
        cwd="/", env=env).stdout
    return json.loads(out)


def count_repo(repo):
    """merged = total_count; reverted = Revert-titled merged PRs (all pages)."""
    env = dict(os.environ)
    cred = os.path.join(os.environ.get("CREDENTIALS_DIRECTORY", "/nonexistent"),
                        "pain-scorer-github")
    if os.path.isfile(cred):
        with open(cred, encoding="utf-8") as f:
            env["GH_TOKEN"] = f.read().strip()
    merged = gh_search(repo, "", 1, 1, env)["total_count"]
    reverted, page = 0, 1
    while True:
        items = gh_search(repo, " Revert in:title", page, 100, env)["items"]
        reverted += sum(1 for i in items
                        if str(i.get("title", "")).startswith("Revert"))
        if len(items) < 100:
            break
        page += 1
    return {"merged": merged, "reverted": reverted}


def publish(rewards, data):
    """Write rewards/score.json (0640) via temp file in the same dir + rename."""
    fd, tmp = tempfile.mkstemp(dir=rewards, prefix=".score.json.")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            os.fchmod(f.fileno(), 0o640)
            json.dump(data, f, sort_keys=True)
            f.write("\n")
        os.rename(tmp, os.path.join(rewards, "score.json"))
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise


def tick(state, counts, rewards=None):
    """Append one line; return (exit_code, message)."""
    chain = os.path.join(state, "chain.log")
    ok, bad = pain_chain.verify(chain)
    if not ok:
        return 1, "chain broken at line %d: nothing appended" % bad
    seq = len(pain_chain._lines(chain)) + 1
    data = dict(counts, seq=seq,
                ts=time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()))
    line = pain_chain.append(chain, data)
    msg = "seq %d merged %d" % (seq, data["merged"])
    if rewards:
        try:
            publish(rewards, dict(data, **split_scores.split(data)))
        except OSError as e:
            return 4, "%s; rewards write failed: %s (line kept)" % (
                msg, type(e).__name__)
    cmd = os.environ.get("PAIN_SCORER_PUSH")
    if cmd:
        err = push(cmd, line)
        if err:
            return 3, "%s; push failed: %s (line kept)" % (msg, err)
    return 0, msg


def push_timeout(default=60.0):
    """PAIN_SCORER_PUSH_TIMEOUT as seconds; any bad or too large value -> default."""
    try:
        t = float(os.environ.get("PAIN_SCORER_PUSH_TIMEOUT", ""))
    except ValueError:
        return default
    return t if 0 < t < 1e6 else default  # nan, inf, huge: default


def push(cmd, line):
    """Pipe line to cmd on stdin; return None or a short error name."""
    timeout = push_timeout()
    try:
        r = subprocess.run(shlex.split(cmd), input=line + "\n", text=True,
                           capture_output=True, timeout=timeout, cwd="/")
    except subprocess.TimeoutExpired:
        return "timeout"
    except (OSError, ValueError) as e:
        return type(e).__name__
    return None if r.returncode == 0 else "exit %d" % r.returncode


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--state", default=DEFAULT_STATE)
    ap.add_argument("--rewards")
    ap.add_argument("--prs")
    ap.add_argument("--repo")
    a = ap.parse_args(argv)
    repo = a.repo or os.environ.get("PAIN_SCORER_REPO")
    if not a.prs and not repo:
        print("no repo: set --repo or PAIN_SCORER_REPO", file=sys.stderr)
        return 2
    try:
        counts = count_github.count_file(a.prs) if a.prs else count_repo(repo)
    except (OSError, ValueError, subprocess.SubprocessError) as e:
        print("tick: no PR list: %s" % type(e).__name__, file=sys.stderr)
        return 2
    code, msg = tick(a.state, counts, a.rewards)
    print(msg, file=sys.stderr if code else sys.stdout)
    return code


if __name__ == "__main__":
    sys.exit(main())
