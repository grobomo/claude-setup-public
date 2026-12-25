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
Each sub-run gets only the env vars its own workflow passes (#497):
see KEEP below. One failing request does not stop the others. Last line:
  results: ok=N failed=M
Master log (#2980, part of #1728): each request writes one line to
tools/master-log, part vps-builder: kind vps-builder.applied (level 1)
or vps-builder.failed (level 2); a refused queue writes one failed
line. An empty queue writes none. Best effort: a missing or failing
writer changes nothing. Env MASTER_LOG_CMD replaces the command (tests).
Exit: 0 all ok, 1 a request failed, 2 bad queue or usage.
"""
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

# Env allowlist per kind (#497): a sign run must not see the SSH
# key, inventory or known_hosts, as sign-log-cert.yml never had
# them. Secrets = the step env of that kind's own workflow; BASE =
# what the scripts and their tools need to run. GITHUB_ACTIONS turns
# on host masking in run-fleet-deploy.sh. Anything else (ALLOW_APPLY,
# a future FLEET_* secret) stays out until it is listed here.
BASE = ("PATH", "HOME", "LANG", "LC_ALL", "TMPDIR", "GITHUB_ACTIONS")
KEEP = {
    # = deploy-fleet.yml step env; ANSIBLE_PLAYBOOK: test override
    "deploy": BASE + ("FLEET_INVENTORY", "FLEET_KNOWN_HOSTS",
                      "FLEET_SSH_KEY", "FLEET_CLAUDE_RO_PUB",
                      "FLEET_WORKER_CTL_PUB", "FLEET_LOG_CA_CERT",
                      "FLEET_LOG_CA_KEY", "ANSIBLE_PLAYBOOK"),
    # = sign-log-cert.yml step env (LOG_* come from the request)
    "sign": BASE + ("FLEET_LOG_CA_CERT", "FLEET_LOG_CA_KEY"),
}


def scoped_env(kind, **request):
    """Only the KEEP[kind] vars from our env, plus the request's."""
    env = {k: os.environ[k] for k in KEEP[kind] if k in os.environ}
    env.update(request)
    return env


def master_log(kind, level, subject, msg):
    """One master-log line, best effort: any failure is swallowed."""
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(
        os.path.dirname(os.path.dirname(HERE)), "tools", "master-log")
    try:
        subprocess.run([cmd, "add", "vps-builder", kind, str(level),
                        subject, msg], stdin=subprocess.DEVNULL,
                       stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=20)
    except Exception:  # noqa: BLE001 -- logging is best effort
        pass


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
        master_log("vps-builder.failed", 2, "queue",
                   "queue refused by the validator, nothing ran")
        die("queue refused by the validator, nothing ran")
    out = dict(line.split("=", 1) for line in p.stdout.splitlines())
    return json.loads(out["deploy"]), json.loads(out["sign"])


def run(label, cmd, env, stdout=None, subject="request"):
    print("== %s" % label, flush=True)
    rc = subprocess.run(cmd, env=env, stdout=stdout).returncode
    print("-> %s" % ("ok" if rc == 0 else "FAILED rc=%d" % rc),
          flush=True)
    if rc == 0:
        master_log("vps-builder.applied", 1, subject, label)
    else:
        master_log("vps-builder.failed", 2, subject,
                   "%s FAILED rc=%d" % (label, rc))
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
        env = scoped_env("deploy", FLEET_TAGS=r["tags"],
                         FLEET_LIMIT=r["limit"],
                         FLEET_CHECK="false" if apply else "true")
        label = "%d/%d deploy-fleet tags=%s limit=%s %s" % (
            n, total, r["tags"], r["limit"] or "(all)",
            "APPLY" if apply else "dry-run")
        ok += run(label, ["sh", os.path.join(HERE, "run-fleet-deploy.sh")],
                  env, subject="deploy-fleet")
    for r in signs:
        n += 1
        env = scoped_env("sign", LOG_NAME=r["name"],
                         LOG_CSR_B64=r["csr_b64"])
        path = os.path.join(outdir, "%02d-%s.crt" % (n, r["name"]))
        with open(path, "w") as f:
            good = run("%d/%d sign-log-cert name=%s" % (n, total, r["name"]),
                       ["sh", os.path.join(HERE, "sign-log-cert.sh")],
                       env, stdout=f, subject="sign-log-cert")
        if good:
            with open(path) as f:
                sys.stdout.write(f.read())  # public cert, as before
        else:
            os.remove(path)
        ok += good
    print("results: ok=%d failed=%d" % (ok, total - ok))
    return 0 if ok == total else 1


sys.exit(main(sys.argv))
