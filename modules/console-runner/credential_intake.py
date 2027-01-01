#!/usr/bin/env python3
"""Practice-run credential intake for the console runner (#1305).

  intake  read a secret from the terminal (no echo; never argv/env),
          write it mode 0600 to PATH (the caller picks a tmpfs dir), schedule its deletion.
  delete  remove the file and log it (also used by ExecStopPost).

Refuses symlinks and refuses to start if the file already exists.
The value is never logged or put in a process argument.
"""
import argparse, getpass, os, stat, subprocess, sys, syslog, time

TAG = "console-runner"
DEFAULT_TTL = 120 * 60


def log(msg, log_file=None):
    syslog.openlog(TAG)
    syslog.syslog(msg)
    if log_file:
        with open(log_file, "a") as f:
            f.write("%s %s\n" % (TAG, msg))


def read_secret():
    if sys.stdin.isatty():
        return getpass.getpass("Credential (hidden): ")
    return sys.stdin.readline().rstrip("\n")


def check_path(path):
    d = os.path.dirname(os.path.abspath(path))
    if os.path.islink(path) or os.path.islink(d):
        raise SystemExit("refused: symlink on target path")
    if not os.path.isdir(d):
        raise SystemExit("refused: no such directory " + d)
    if os.stat(d).st_mode & 0o022:
        raise SystemExit("refused: directory is writable by group or others")
    if os.path.lexists(path):
        raise SystemExit("refused: file already exists")


def write_secret(path, secret, owner):
    check_path(path)
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW
    fd = os.open(path, flags, 0o600)
    try:
        os.fchmod(fd, 0o600)
        if owner:  # root only; tests pass no owner
            import pwd
            u = pwd.getpwnam(owner)
            os.fchown(fd, u.pw_uid, u.pw_gid)
        data = secret.encode()
        while data:
            data = data[os.write(fd, data):]
    except BaseException:
        os.close(fd)
        fd = -1
        try:
            os.unlink(path)
        except FileNotFoundError:
            pass
        raise
    finally:
        if fd >= 0:
            os.close(fd)


def delete(path, log_file=None, why="timer"):
    try:
        st = os.lstat(path)
    except FileNotFoundError:
        return
    if not stat.S_ISREG(st.st_mode):
        log("delete refused: not a regular file (%s)" % why, log_file)
        return
    os.unlink(path)
    log("credential file deleted (%s)" % why, log_file)


def schedule(path, ttl, mode, log_file):
    me = os.path.abspath(__file__)
    cmd = [sys.executable, me, "delete", "--path", path, "--why", "timer"]
    if log_file:
        cmd += ["--log-file", log_file]
    if mode == "systemd":
        run = ["systemd-run", "--quiet", "--on-active=%ds" % ttl,
               "--unit=console-runner-delete-%d" % int(time.time())]
        subprocess.run(run + cmd, check=True)
    else:  # local: detached sleeper, for tests and non-systemd hosts
        subprocess.Popen(
            ["sh", "-c", 'sleep "$1"; shift; exec "$@"', "sh",
             str(ttl)] + cmd, start_new_session=True,
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL)


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__)
    s = p.add_subparsers(dest="cmd", required=True)
    for name in ("intake", "delete"):
        q = s.add_parser(name)
        q.add_argument("--path", required=True)
        q.add_argument("--log-file")
    s.choices["intake"].add_argument("--owner", default="console-runner")
    s.choices["intake"].add_argument("--ttl", type=int, default=DEFAULT_TTL)
    s.choices["intake"].add_argument(
        "--timer", choices=("systemd", "local"), default="systemd")
    s.choices["delete"].add_argument("--why", default="stop")
    a = p.parse_args(argv)
    if a.cmd == "delete":
        delete(a.path, a.log_file, a.why)
        return 0
    if not 1 <= a.ttl <= DEFAULT_TTL:
        raise SystemExit("refused: --ttl must be 1..%d seconds" % DEFAULT_TTL)
    secret = read_secret()
    if not secret:
        raise SystemExit("refused: empty credential")
    write_secret(a.path, secret, a.owner if a.owner != "none" else None)
    try:
        schedule(a.path, a.ttl, a.timer, a.log_file)
    except BaseException:
        delete(a.path, a.log_file, "intake failed")
        raise
    log("credential file written, deletes in %ds" % a.ttl, a.log_file)
    return 0


if __name__ == "__main__":
    sys.exit(main())
