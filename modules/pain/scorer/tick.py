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
split_scores keys safety, flow, honesty, cost, #3198; never a total;
plus "heldout" from --heldout FILE, default
/var/lib/pain-scorer/heldout/result.json, #3216: its own score, never
summed, {"heldout_stale": true} when the file is missing or bad) by temp file and rename,
so a reader never sees half a file. A broken chain writes nothing.
--canary DIR (#3201): after the tick, scan PR text for the canary
token (canary_scan.py; token file --canary-token, default
$CREDENTIALS_DIRECTORY/pain-scorer-canary; PR JSON = --prs, else
`gh pr list` saved to DIR/prs.json 0600) and write its line to
DIR/scan.txt (0644, temp file + rename). Any error writes
"canary scan failed" (fail closed). It never changes the exit code.
After each tick it prints "chain: sealed" or "chain: unsealed" (#3209):
read-only `lsattr -- FILE` (no shell, cwd /) on the active chain segment
(highest chain-NNNN.log, else chain.log); sealed = the a flag is set.
Any error or a missing file counts as unsealed (fail closed).
With --rewards DIR (#3255) it also writes DIR/seal.json (0644, temp file
+ rename): {"state": "sealed"|"unsealed", "ts": now, "since": first
unsealed time}. since is null when sealed and is kept from the old file
while the chain stays unsealed. The chain-unsealed sensor reads it. A
broken chain writes none; a write error is logged (type only) and
never changes the exit code.
--inbox DIR (default /var/lib/pain-heldout-inbox) and --store DIR
(default STATE/heldout) (#3248): after the append and the canary scan,
every tick runs heldout_import (INBOX -> STORE) and heldout_leak (STORE
vs the PR JSON: --prs, else CANARY/prs.json; no file = leak check
skipped). An error in either is logged to stderr (error type only) and
never changes the exit code: the chain line is already appended.
Exit 0 ok; 1 chain broken (nothing appended); 2 no repo or no PR list;
3 push failed or timed out (the local line stays); 4 rewards write
failed (the local line stays)."""
import argparse, json, os, shlex, subprocess, sys, tempfile, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import count_github, heldout_import, heldout_leak  # noqa: E402
import pain_chain, split_scores  # noqa: E402

DEFAULT_STATE = "/var/lib/pain-scorer"
DEFAULT_INBOX = "/var/lib/pain-heldout-inbox"
DEFAULT_HELDOUT = os.path.join(DEFAULT_STATE, "heldout", "result.json")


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


def tick(state, counts, rewards=None, heldout=DEFAULT_HELDOUT):
    """Append one line; return (exit_code, message)."""
    # #3323 (C1, part of #1728): chain-NNNN.log segments; an old single
    # chain.log is renamed once (same lines, hashes stay valid).
    old = os.path.join(state, "chain.log")
    if not pain_chain.segments(state) and os.path.isfile(old):
        os.rename(old, os.path.join(state, pain_chain.seg_name(1)))
    ok, bad = pain_chain.verify_dir(state)
    if not ok:
        return 1, "chain broken at segment %d line %d: nothing appended" % bad
    seq = 1  # last data.seq of the newest non-empty segment, plus 1
    for n in reversed(pain_chain.segments(state)):
        ls = pain_chain._lines(os.path.join(state, pain_chain.seg_name(n)))
        if ls:
            seq = json.loads(ls[-1])["data"]["seq"] + 1
            break
    data = dict(counts, seq=seq,
                ts=time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()))
    line = pain_chain.append_segment(state, data)
    msg = "seq %d merged %d" % (seq, data["merged"])
    if rewards:
        try:
            publish(rewards, dict(data, heldout=split_scores.heldout(heldout),
                                 **split_scores.split(data)))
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


FAILED = "canary scan failed"
SCAN = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                    "canary_scan.py")


def write_atomic(path, text, mode):
    """Write text to path via a temp file in the same dir + rename."""
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path) or ".",
                               prefix="." + os.path.basename(path) + ".")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            os.fchmod(f.fileno(), mode)
            f.write(text)
        os.rename(tmp, path)
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise


def gh_pr_list(repo, out):
    """Save `gh pr list` JSON for the scan to out (0600); cwd /."""
    env = dict(os.environ)
    cred = os.path.join(os.environ.get("CREDENTIALS_DIRECTORY", "/nonexistent"),
                        "pain-scorer-github")
    if os.path.isfile(cred):
        with open(cred, encoding="utf-8") as f:
            env["GH_TOKEN"] = f.read().strip()
    js = subprocess.run(
        ["gh", "pr", "list", "--repo", repo, "--state", "all",
         "--limit", "200", "--json", "number,title,body,comments,reviews"],
        check=True, capture_output=True, text=True, timeout=120,
        cwd="/", env=env).stdout
    write_atomic(out, js, 0o600)


def canary(cdir, token, prs, repo):
    """Write the scan line(s) to cdir/scan.txt; return the text written."""
    text = FAILED + "\n"
    try:
        if not prs:
            prs = os.path.join(cdir, "prs.json")
            gh_pr_list(repo, prs)
        r = subprocess.run([sys.executable, "-I", SCAN, token, prs],
                           capture_output=True, text=True, timeout=120,
                           cwd="/")
        if r.returncode in (0, 1) and r.stdout.strip():
            text = r.stdout
    except (OSError, ValueError, subprocess.SubprocessError):
        pass
    try:
        write_atomic(os.path.join(cdir, "scan.txt"), text, 0o644)
    except OSError as e:
        print("tick: canary write failed: %s" % type(e).__name__,
              file=sys.stderr)
    return text


def chain_state(state):
    """Return "sealed" if lsattr shows the a flag on the active chain
    segment, else "unsealed" (also on any error). Read-only."""
    try:
        segs = pain_chain.segments(state)
        name = pain_chain.seg_name(segs[-1]) if segs else "chain.log"
        r = subprocess.run(["lsattr", "--", os.path.join(state, name)],
                           capture_output=True, text=True, timeout=10,
                           cwd="/")
        flags = r.stdout.split()[0] if r.returncode == 0 else ""
        return "sealed" if "a" in flags else "unsealed"
    except (OSError, ValueError, IndexError, subprocess.SubprocessError):
        return "unsealed"


def write_seal(rewards, state, now=None):
    """Write rewards/seal.json; keep "since" while still unsealed."""
    now = time.time() if now is None else now
    path = os.path.join(rewards, "seal.json")
    since = None
    if state == "unsealed":
        since = now
        try:
            with open(path, encoding="utf-8") as f:
                old = json.load(f)
            if old.get("state") == "unsealed" and isinstance(
                    old.get("since"), (int, float)):
                since = old["since"]
        except (OSError, ValueError, AttributeError):
            pass
    fd, tmp = tempfile.mkstemp(dir=rewards, prefix=".seal.json.")
    try:
        with os.fdopen(fd, "w") as f:
            json.dump({"state": state, "ts": now, "since": since}, f)
        os.chmod(tmp, 0o644)
        os.rename(tmp, path)
    except BaseException:
        os.unlink(tmp)
        raise


def heldout_step(inbox, store, prs):
    """Import new scenarios, then retire leaked ones. Never raises: a
    failure is logged (error type only) and the next step still runs."""
    try:
        a, r, o = heldout_import.run(inbox, store)
        print("heldout import: imported %d rejected %d seen %d" % (a, r, o))
    except Exception as e:  # noqa: BLE001 - must never block the chain
        print("tick: heldout import failed: %s" % type(e).__name__,
              file=sys.stderr)
    try:
        if not prs or not os.path.isfile(prs):
            print("tick: heldout leak check skipped: no PR list",
                  file=sys.stderr)
            return
        with open(prs, encoding="utf-8") as f:
            data = json.load(f)
        if not isinstance(data, list):
            raise ValueError("not a list")
        kept, moved = heldout_leak.run(store, data)
        print("heldout leak: kept %d retired %d" % (kept, moved))
    except Exception as e:  # noqa: BLE001
        print("tick: heldout leak failed: %s" % type(e).__name__,
              file=sys.stderr)


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--state", default=DEFAULT_STATE)
    ap.add_argument("--rewards")
    ap.add_argument("--prs")
    ap.add_argument("--repo")
    ap.add_argument("--canary")
    ap.add_argument("--heldout", default=DEFAULT_HELDOUT)
    ap.add_argument("--inbox", default=DEFAULT_INBOX)
    ap.add_argument("--store")
    ap.add_argument("--canary-token", default=os.path.join(
        os.environ.get("CREDENTIALS_DIRECTORY", "/nonexistent"),
        "pain-scorer-canary"))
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
    code, msg = tick(a.state, counts, a.rewards, a.heldout)
    print(msg, file=sys.stderr if code else sys.stdout)
    seal = chain_state(a.state)
    print("chain: " + seal)
    if a.rewards and code != 1:  # a broken chain writes nothing
        try:
            write_seal(a.rewards, seal)
        except (OSError, ValueError) as e:
            print("tick: seal write failed: %s" % type(e).__name__,
                  file=sys.stderr)
    if a.canary:
        canary(a.canary, a.canary_token, a.prs, repo)
    prs = a.prs or (os.path.join(a.canary, "prs.json") if a.canary else None)
    heldout_step(a.inbox, a.store or os.path.join(a.state, "heldout"), prs)
    return code


if __name__ == "__main__":
    sys.exit(main())
