#!/usr/bin/python3 -I
"""close-recovered-ci-cards: finish CI role cards whose alarm cleared (#2741).

Usage: close-recovered-ci-cards.py [--dry-run]

For each open card labelled role:ci plus infra or flake: the job name is
the middle of the key in its title (`ci:JOB:infra`, `ci:JOB:flake`). If
that job's newest 3 completed runs on main, created after the card, all
passed: one note with the 3 run ids (secretary say --no-ask), then
`board verify N --no-test ...` (#167: only the user closes an open card;
Verify closes by itself after QA_HOURS). Left alone: no job name in the
title, fewer than 3 runs since, or any of the 3 not a success.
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
KEY_RE = re.compile(r"\bci:([\w.-]+):(infra|flake)\b", re.I)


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
                        "number,title,createdAt,labels") or []
        cards = [c for c in cards if {l.get("name") for l in c.get("labels", [])}
                 & {"infra", "flake"}]
        todo = []
        for c in sorted(cards, key=lambda c: c["number"]):
            job = job_of(c.get("title"))
            if not job:
                print(f"#{c['number']}: no job name in the title; left")
                continue
            todo.append((c, job))
        if not todo:
            print(f"{len(cards)} infra/flake card(s), none to check")
            return 0
        runs = Runs(CI.REPO, min(c["createdAt"] for c, _ in todo))
        closed = 0
        for c, job in todo:
            n, res = c["number"], runs.results(job, c["createdAt"])
            ids = verdict(res)
            if ids is None:
                print(f"#{n}: job {job}: {len(res)} run(s) since, "
                      f"{sum(x != 'success' for _, x in res)} not passed; left")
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
