#!/usr/bin/python3 -I
"""cloud-cert-helper: unix socket service run by the cloud-cert user (#1386).

  cloud-cert-helper.py SOCKET CERT_DIR

Under systemd socket activation (LISTEN_FDS=1 and LISTEN_PID is our
pid) it serves fd 3 and SOCKET is unused: systemd owns the socket and
sets its group and mode. Otherwise it binds SOCKET itself (mode 660;
used by tests). It never chowns: a non-root user may only pick a group
it belongs to, so chown(2) would fail with EPERM. Line protocol, one
request per connection:
  ping    -> "pong"
  status  -> "subject=... notAfter=..." of CERT_DIR/leaf.crt, or "no-cert"
Never returns key bytes. Signing is added by a later part.
"""
import os, socket, subprocess, sys

def status(cert_dir):
    crt = os.path.join(cert_dir, "leaf.crt")
    if os.path.islink(crt) or not os.path.isfile(crt):
        return "no-cert"
    r = subprocess.run(["openssl", "x509", "-in", crt, "-noout", "-subject", "-enddate"],
                       capture_output=True, text=True, timeout=10)
    if r.returncode != 0:
        return "bad-cert"
    return " ".join(r.stdout.split("\n")).strip()

def reply(cmd, cert_dir):
    if cmd == "ping":
        return "pong"
    if cmd == "status":
        return status(cert_dir)
    return "error unknown command"

def main(argv):
    if len(argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    path, cert_dir = argv[1], argv[2]
    if os.environ.get("LISTEN_FDS") == "1" and \
            os.environ.get("LISTEN_PID") == str(os.getpid()):
        srv = socket.socket(fileno=3)
    else:
        if os.path.lexists(path):
            os.unlink(path)  # stale socket from a crash (dir is ours)
        srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        old = os.umask(0o117)  # socket created 660
        srv.bind(path)
        os.umask(old)
        srv.listen(8)
    while True:
        c, _ = srv.accept()
        with c:
            c.settimeout(5)
            try:
                cmd = c.recv(64).decode("ascii", "replace").strip()
                c.sendall((reply(cmd, cert_dir) + "\n").encode())
            except OSError:
                pass

if __name__ == "__main__":
    sys.exit(main(sys.argv))
