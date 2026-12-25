#!/usr/bin/python3 -I
"""close-recovered-ci-cards: finish CI role cards whose alarm cleared (#2741).

Usage: close-recovered-ci-cards.py [--dry-run]

For each open card labelled role:ci plus infra, flake or ci (main-regression
cards): the jobs to watch. The title key is `ci:SLUG:infra|flake|main-
regression`; the ci role writes a cause slug there, not always the job name.
So the card body is read too: its 'Runs' line gives run ids (bare numbers or
.../runs/ID urls); the jobs that failed (conclusion failure) in at least half
of the readable runs are the jobs to watch. No readable run: the key middle
is the job name. The names are kept per card number in
STATE_DIR/ci-card-jobs.json, so a card's runs are read once (the clock job
has 60 s). The card is finished when EVERY such job passed its newest 3
completed runs on main, created after the card: one note with the run ids
(secretary say --no-ask), then `board verify N --no-test ...` (#167: only
the user closes an open card; Verify closes by itself after QA_HOURS). Left
alone: no job name, fewer than 3 runs since, or any of the 3 not a success.
At most MAX_CLOSES cards per run. No LLM.

Env: CI_REPO, REPO (as tools/report-ci-health), GH, BOARD, SECRETARY
(tests), STATE_DIR (STOP-ALL: do nothing). Exit 0; 2 on a gh error.
"""
import importlib.machinery, importlib.util, json, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.abspath(os.path.join(HERE, "..", "..", "..", "tools"))
MAX_CLOSES = 10
NEED = 3          # passing runs needed since the card was filed
MAX_RUNS = 20     # workflow runs whose jobs are read (the clock job has 60 s)
KEY_RE = re.compile(r"\bci:([\w.-]+):(infra|flake|main-regression)\b", re.I)
RUNS_RE = re.compile(r"^[^\n\w]*(?:\d+[.)]\s*)?\W*Runs\b[^\n]*", re.I | re.M)
ID_RE = re.compile(r"/runs/(\d+)|(?<![\w/.-])(\d{6,})(?![\w.-])")
LABELS = {"infra", "flake", "ci"}
MAX_CARD_RUNS = 6   # run ids read per card


def load(path, name):
    spec = importlib.util.spec_from_loader(
        name, importlib.machinery.SourceFileLoader(name, path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


CI = load(os.path.join(TOOLS, "report-ci-health"), "report_ci_health")


def gh_json(*args):
    r = subprocess.run([os.environ.get("GH") or "gh", *args],
                       capture_output=True, text=True, timeout=20)
    if r.returncode:
        raise RuntimeError((r.stderr or r.stdout).strip()[:200] or "gh failed")
    return json.loads(r.stdout or "null")


def job_of(title):
    """The job name from a `ci:JOB:infra|flake` key, else None."""
    m = KEY_RE.search(title or "")
    return m.group(1) if m else None


def verdict(results):
    """results: newest-first (run_id, conclusion) of one job since the card.
    -> run ids to cite when the newest NEED all passed, else None."""
    last = results[:NEED]
    if len(last) < NEED or any(c != "success" for _, c in last):
        return None
    return [rid for rid, _ in last]


def run_ids(body):
    """Run ids from the 'Runs' line of a card body (first MAX_CARD_RUNS)."""
    m = RUNS_RE.search(body or "")
    ids = []
    for a, b in ID_RE.findall(m.group(0) if m else ""):
        if (a or b) not in ids:
            ids.append(a or b)
    return ids[:MAX_CARD_RUNS]


def failed_jobs(repo, ids):
    """Job names that failed in at least half of the readable runs of IDS.
    -> (names, all_read). Names empty when no run could be read."""
    seen, count = 0, {}
    for rid in ids:
        try:
            jobs = gh_json("api", f"repos/{repo}/actions/runs/{rid}/jobs"
                           ).get("jobs", [])
        except (RuntimeError, AttributeError, ValueError):
            continue
        seen += 1
        for n in {j.get("name", "") for j in jobs
                  if j.get("conclusion") == "failure"} - {""}:
            count[n] = count.get(n, 0) + 1
    return sorted(n for n, k in count.items() if 2 * k >= seen), seen == len(ids)


def card_jobs(card, repo, cache, calls):
    """Job names to watch for CARD; CACHE (state) is updated on a full read."""
    n, ids = str(card["number"]), run_ids(card.get("body"))
    hit = cache.get(n)
    if hit and hit.get("runs") == ids:
        return hit["names"]
    if ids:
        names, full = failed_jobs(repo, ids)
        if names and full:
            cache[n] = {"runs": ids, "names": names}
            calls.append(n)
        if names:
            return names
    mid = job_of(card.get("title"))
    return [mid] if mid else []


def load_state(path):
    try:
        d = json.load(open(path))
        return d if isinstance(d, dict) else {}
    except (OSError, ValueError):
        return {}


class Runs:
    """Completed runs on main (newest first), jobs read lazily and cached."""

    def __init__(self, repo, since):
        self.repo, self.jobs = repo, {}
        data = gh_json("api", f"repos/{repo}/actions/runs", "-X", "GET",
                       "-f", "branch=main", "-f", "status=completed",
                       "-f", f"created=>={since}", "-f", "per_page=100")
        runs = (data or {}).get("workflow_runs", [])
        self.runs = sorted(runs, key=lambda r: r.get("created_at", ""),
                           reverse=True)[:MAX_RUNS]

    def results(self, job, since):
        """Newest-first (run_id, conclusion) of JOB in runs after SINCE.
        Skipped jobs are not runs."""
        out = []
        for r in self.runs:
            if r.get("created_at", "") <= since or len(out) >= NEED:
                continue
            rid = r["id"]
            if rid not in self.jobs:
                self.jobs[rid] = gh_json(
                    "api", f"repos/{self.repo}/actions/runs/{rid}/jobs"
                ).get("jobs", [])
            for j in self.jobs[rid]:
                if j.get("name", "").lower() == job.lower() \
                        and j.get("conclusion") not in ("skipped", None):
                    out.append((rid, j.get("conclusion")))
        return out


def main(argv):
    dry = "--dry-run" in argv
    sd = os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup")
    if os.path.exists(os.path.join(sd, "STOP-ALL")):
        print("STOP-ALL set; skipping")
        return 0
    try:
        CI.resolve_repos()
        if not CI.BOARD_REPO:
            raise RuntimeError("no board repo (REPO in env or board.env)")
        cards = gh_json("issue", "list", "-R", CI.BOARD_REPO, "--state",
                        "open", "--label", "role:ci", "-L", "200", "--json",
                        "number,title,body,createdAt,labels") or []
        cards = [c for c in cards if {l.get("name") for l in c.get("labels", [])}
                 & LABELS]
        sp = os.path.join(sd, "ci-card-jobs.json")
        cache, fresh, todo = load_state(sp), [], []
        for c in sorted(cards, key=lambda c: c["number"]):
            jobs = card_jobs(c, CI.REPO, cache, fresh)
            if not jobs:
                print(f"#{c['number']}: no job name; left")
                continue
            todo.append((c, jobs))
        if fresh and not dry:
            live = {str(c["number"]) for c in cards}
            os.makedirs(sd, exist_ok=True)
            tmp = sp + ".tmp"
            json.dump({k: v for k, v in cache.items() if k in live},
                      open(tmp, "w"))
            os.replace(tmp, sp)
        if not todo:
            print(f"{len(cards)} CI card(s), none to check")
            return 0
        runs = Runs(CI.REPO, min(c["createdAt"] for c, _ in todo))
        closed = 0
        for c, jobs in todo:
            n, job, ids = c["number"], " + ".join(jobs), set()
            for j in jobs:
                res = runs.results(j, c["createdAt"])
                v = verdict(res)
                if v is None:
                    print(f"#{n}: job {j}: {len(res)} run(s) since, "
                          f"{sum(x != 'success' for _, x in res)} "
                          "not passed; left")
                    break
                ids.update(v)
            else:
                ids = sorted(ids, reverse=True)
            if not ids or isinstance(ids, set):
                continue
            if closed >= MAX_CLOSES:
                print(f"#{n}: cap of {MAX_CLOSES} reached; next run")
                continue
            note = (f"CI role: job {job} passed its last {NEED} runs on main "
                    f"since this card ({', '.join(map(str, ids))}). Alarm "
                    "cleared: moving to Verify.")
            print(f"#{n}: job {job} passed {ids}"
                  + ("; would finish" if dry else "; finishing"))
            closed += 1
            if dry:
                continue
            r = CI.run_tool("secretary", "say", "--no-ask", f"{CI.BOARD_REPO}#{n}", note)
            if r.returncode:
                print(f"#{n}: note failed, left: {CI.error_tail(r.stderr, r.stdout)}",
                      file=sys.stderr)
                continue
            r = CI.run_tool("board", "verify", str(n), "--no-test",
                            f"role ci: job {job} green {NEED} times on main")
            if r.returncode:
                print(f"#{n}: board verify failed: "
                      f"{CI.error_tail(r.stderr, r.stdout)}", file=sys.stderr)
    except (RuntimeError, OSError, ValueError, KeyError, TypeError,
            subprocess.SubprocessError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
