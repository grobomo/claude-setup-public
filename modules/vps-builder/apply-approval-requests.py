#!/usr/bin/python3 -I
"""Apply every queued fleet request inside ONE gated job (#453).

Why one job: spike 2 (wiki/howto/apply-pending-approvals.md) showed
that a "fleet" job which starts after the approval tap asks again.
So a batch of jobs run one after another costs one tap per request.
One job that loops costs one tap for the whole queue.

Called by .github/workflows/apply-pending-approvals.yml in the job
the "fleet" environment gates. The secrets arrive as env vars, as in
deploy-fleet.yml and sign-log-cert.yml. No logic is copied: each
request runs the same script those workflows run:
  deploy-fleet  -> run-fleet-deploy.sh   (FLEET_TAGS/LIMIT/CHECK)
  sign-log-cert -> sign-log-cert.sh      (LOG_NAME, LOG_CSR_B64)

Usage: apply-approval-requests.py QUEUE.json OUTDIR
  QUEUE.json  checked again by validate-approval-requests.py first
  OUTDIR      signed certs go here as NN-NAME.crt (public)
  ALLOW_APPLY env: "true" lets requests with apply=true apply;
              anything else = every deploy is a dry run.
One failing request does not stop the others. Last line:
  results: ok=N failed=M
Exit: 0 all ok, 1 a request failed, 2 bad queue or usage.
"""
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def die(msg):
    print("apply-approval-requests: " + msg, file=sys.stderr)
    sys.exit(2)


def load(queue):
    """Run the validator; return (deploys, signs) or exit 2."""
    p = subprocess.run(
        [sys.executable, "-I",
         os.path.join(HERE, "validate-approval-requests.py"), queue],
        capture_output=True, text=True)
    sys.stderr.write(p.stderr)
    if p.returncode != 0:
        die("queue refused by the validator, nothing ran")
    out = dict(line.split("=", 1) for line in p.stdout.splitlines())
    return json.loads(out["deploy"]), json.loads(out["sign"])


def run(label, cmd, env, stdout=None):
    print("== %s" % label, flush=True)
    rc = subprocess.run(cmd, env=env, stdout=stdout).returncode
    print("-> %s" % ("ok" if rc == 0 else "FAILED rc=%d" % rc),
          flush=True)
    return rc == 0


def main(argv):
    if len(argv) != 3:
        die("usage: apply-approval-requests.py QUEUE.json OUTDIR")
    queue, outdir = argv[1], argv[2]
    deploys, signs = load(queue)
    allow = os.environ.get("ALLOW_APPLY") == "true"
    os.makedirs(outdir, exist_ok=True)
    total = len(deploys) + len(signs)
    n = ok = 0
    for r in deploys:
        n += 1
        apply = r["apply"] and allow
        env = dict(os.environ, FLEET_TAGS=r["tags"],
                   FLEET_LIMIT=r["limit"],
                   FLEET_CHECK="false" if apply else "true")
        label = "%d/%d deploy-fleet tags=%s limit=%s %s" % (
            n, total, r["tags"], r["limit"] or "(all)",
            "APPLY" if apply else "dry-run")
        ok += run(label, ["sh", os.path.join(HERE, "run-fleet-deploy.sh")],
                  env)
    for r in signs:
        n += 1
        env = dict(os.environ, LOG_NAME=r["name"], LOG_CSR_B64=r["csr_b64"])
        path = os.path.join(outdir, "%02d-%s.crt" % (n, r["name"]))
        with open(path, "w") as f:
            good = run("%d/%d sign-log-cert name=%s" % (n, total, r["name"]),
                       ["sh", os.path.join(HERE, "sign-log-cert.sh")],
                       env, stdout=f)
        if good:
            with open(path) as f:
                sys.stdout.write(f.read())  # public cert, as before
        else:
            os.remove(path)
        ok += good
    print("results: ok=%d failed=%d" % (ok, total - ok))
    return 0 if ok == total else 1


sys.exit(main(sys.argv))
