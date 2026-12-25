#!/usr/bin/env python3
"""Pain scorer tick (#3124, part of #1728): count merged PRs, append one
chain line. No root. usage: tick.py [--state DIR] [--prs FILE]
Without --prs it runs `gh pr list --state all --json number,title,mergedAt`.
Exit 0 ok; 1 chain broken (nothing appended); 2 no PR list."""
import argparse, json, os, subprocess, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import count_github, pain_chain  # noqa: E402

DEFAULT_STATE = "/var/lib/pain-scorer"


def load_prs(path):
    if path:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    out = subprocess.run(
        ["gh", "pr", "list", "--state", "all", "--limit", "1000",
         "--json", "number,title,mergedAt"],
        check=True, capture_output=True, text=True, timeout=120).stdout
    return json.loads(out)


def tick(state, prs):
    """Append one line; return (exit_code, message)."""
    chain = os.path.join(state, "chain.log")
    ok, bad = pain_chain.verify(chain)
    if not ok:
        return 1, "chain broken at line %d: nothing appended" % bad
    seq = len(pain_chain._lines(chain)) + 1
    data = dict(count_github.count(prs), seq=seq,
                ts=time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()))
    pain_chain.append(chain, data)
    return 0, "seq %d merged %d" % (seq, data["merged"])


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--state", default=DEFAULT_STATE)
    ap.add_argument("--prs")
    a = ap.parse_args(argv)
    try:
        prs = load_prs(a.prs)
    except (OSError, ValueError, subprocess.SubprocessError) as e:
        print("tick: no PR list: %s" % type(e).__name__, file=sys.stderr)
        return 2
    code, msg = tick(a.state, prs)
    print(msg, file=sys.stderr if code else sys.stdout)
    return code


if __name__ == "__main__":
    sys.exit(main())
