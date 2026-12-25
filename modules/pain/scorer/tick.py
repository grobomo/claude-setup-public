#!/usr/bin/env python3
"""Pain scorer tick (#3124, part of #1728): count merged PRs, append one
chain line. No root. usage: tick.py [--state DIR] [--prs FILE | --repo OWNER/NAME]
Without --prs it asks the GitHub search API for OWNER/NAME (or env
PAIN_SCORER_REPO): merged = total_count, reverted = Revert-titled.
Exit 0 ok; 1 chain broken (nothing appended); 2 no repo or no PR list."""
import argparse, json, os, subprocess, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import count_github, pain_chain  # noqa: E402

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


def tick(state, counts):
    """Append one line; return (exit_code, message)."""
    chain = os.path.join(state, "chain.log")
    ok, bad = pain_chain.verify(chain)
    if not ok:
        return 1, "chain broken at line %d: nothing appended" % bad
    seq = len(pain_chain._lines(chain)) + 1
    data = dict(counts, seq=seq,
                ts=time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()))
    pain_chain.append(chain, data)
    return 0, "seq %d merged %d" % (seq, data["merged"])


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--state", default=DEFAULT_STATE)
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
    code, msg = tick(a.state, counts)
    print(msg, file=sys.stderr if code else sys.stdout)
    return code


if __name__ == "__main__":
    sys.exit(main())
