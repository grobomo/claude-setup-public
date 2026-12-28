#!/usr/bin/env python3
"""Pack one console session as one verifiable archive (#3653, pin of #1199).

  export_session.py --session DIR --out FILE

Reads DIR/actions.jsonl (run_survey.py or run_change.py) and the shots
its lines name. Writes FILE, a tar.gz holding actions.jsonl, every
shots/NNNN.txt a log line names and SHA256SUMS (`sha256sum -c` format).
The same session always gives the same bytes. Last stdout line:
  export ok SHA256_OF_FILE
Exit 0 good; 2 on bad usage, a broken hash chain, a symlink anywhere
in DIR, a missing or oddly named shot, an --out that already exists
or an --out inside the repo tree, #3850 (nothing is written then). It never changes DIR and never overwrites.
"""
import argparse
import gzip
import hashlib
import io
import json
import os
import re
import sys
import tarfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from console_runner import verify_chain  # noqa: E402

REPO = os.path.realpath(os.path.join(HERE, "..", ".."))
SHOT = re.compile(r"^shots/[0-9]{4}\.txt$")


def collect(d):
    """Return {archive name: bytes} or raise ValueError."""
    if os.path.islink(d) or not os.path.isdir(d):
        raise ValueError("session is not a plain directory: %s" % d)
    for root, dirs, files in os.walk(d):
        for n in dirs + files:
            if os.path.islink(os.path.join(root, n)):
                raise ValueError("session holds a symlink: %s" % n)
    try:
        with open(os.path.join(d, "actions.jsonl"), "rb") as f:
            raw = f.read()
        lines = raw.decode("utf-8").splitlines()
        if not lines or not verify_chain(lines):
            raise ValueError("log is empty or its chain is broken")
        shots = [json.loads(x)["shot"] for x in lines]
    except (OSError, ValueError, KeyError, TypeError) as e:
        raise ValueError("log unreadable or chain broken: %s" % e)
    files = {"actions.jsonl": raw}
    for s in shots:
        if not isinstance(s, str) or not SHOT.match(s):
            raise ValueError("bad shot name in log: %r" % (s,))
        try:
            with open(os.path.join(d, s), "rb") as f:
                files[s] = f.read()
        except OSError as e:
            raise ValueError("shot unreadable: %s (%s)" % (s, e))
    return files


def build(files):
    sums = "".join("%s  %s\n" % (hashlib.sha256(b).hexdigest(), n)
                   for n, b in sorted(files.items()))
    files = dict(files, SHA256SUMS=sums.encode())
    buf = io.BytesIO()
    with gzip.GzipFile(fileobj=buf, mode="wb", mtime=0) as gz:
        with tarfile.open(fileobj=gz, mode="w", format=tarfile.PAX_FORMAT) as t:
            for n, b in sorted(files.items()):
                ti = tarfile.TarInfo(n)
                ti.size, ti.mode, ti.mtime = len(b), 0o644, 0
                t.addfile(ti, io.BytesIO(b))
    return buf.getvalue()


def refuse_in_repo(path):
    """ValueError if path would land inside the repo tree (#3850)."""
    parent = os.path.realpath(os.path.dirname(os.path.abspath(path)))
    if os.path.commonpath([parent, REPO]) == REPO:
        raise ValueError("out is inside the repo: %s" % path)


def write_new(path, data):
    """Create path with data; ValueError if it exists (no overwrite)."""
    if os.path.lexists(path):
        raise ValueError("out already exists: %s" % path)
    tmp = "%s.tmp%d" % (path, os.getpid())
    try:
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "wb") as f:
            f.write(data)
        os.link(tmp, path)  # fails if path appeared meanwhile
    except FileExistsError:
        raise ValueError("out already exists: %s" % path)
    except OSError as e:
        raise ValueError("cannot write out: %s" % e)
    finally:
        try:
            os.unlink(tmp)
        except OSError:
            pass


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--session", required=True)
    ap.add_argument("--out", required=True)
    try:
        a = ap.parse_args(argv)
    except SystemExit:
        return 2
    try:
        refuse_in_repo(a.out)
        if os.path.lexists(a.out):
            raise ValueError("out already exists: %s" % a.out)
        data = build(collect(a.session))
        write_new(a.out, data)
    except ValueError as e:
        print("export refused: %s" % e, file=sys.stderr)
        return 2
    print("export ok %s" % hashlib.sha256(data).hexdigest())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
