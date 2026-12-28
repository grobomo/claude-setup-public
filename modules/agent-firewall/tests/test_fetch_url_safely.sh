#!/bin/bash
# Offline tests for fetch-url-safely (#117). DNS and connect are
# stubbed; a local server stands in for "a public site". No traffic
# leaves the machine. S=path overrides the script (mutation checks).
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/fetch-url-safely"}
export S
python3 -I - <<'EOF'
import http.server, importlib.machinery, importlib.util, ipaddress
import json, os, socket, subprocess, sys, threading, time
S = os.environ["S"]
ld = importlib.machinery.SourceFileLoader("f", S)
spec = importlib.util.spec_from_loader("f", ld)
f = importlib.util.module_from_spec(spec); ld.exec_module(f)
P, F = [0], [0]


def check(name, ok, out=""):
    if ok:
        print("PASS  " + name); P[0] += 1
    else:
        print("FAIL  " + name); print("      out: %r" % (out,)); F[0] += 1


def refused(url, want="", own=frozenset()):
    try:
        f.fetch(url, own=set(own))
    except f.Refused as e:
        return want in str(e), str(e)
    return False, "not refused"


# Local server = the "public site" 93.184.216.34 (stub mapping).
BIG = b"x" * 1_100_000
HITS = []
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def send(self, code, hdrs, body=b""):
        self.send_response(code)
        for k, v in hdrs.items(): self.send_header(k, v)
        self.send_header("Connection", "close"); self.end_headers()
        try: self.wfile.write(body)
        except OSError: pass
    def do_GET(self):
        p = self.path
        if p == "/ok": self.send(200, {"Content-Type": "text/html; charset=utf-8"}, "hi é".encode())
        elif p == "/md": self.send(200, {"Content-Type": "text/markdown; charset=utf-8"}, b"# Hi")
        elif p == "/png": self.send(200, {"Content-Type": "image/png"}, b"PNG")
        elif p == "/big": self.send(200, {"Content-Type": "text/plain"}, BIG)
        elif p == "/gz": self.send(200, {"Content-Type": "text/plain", "Content-Encoding": "gzip"}, b"z")
        elif p == "/404": self.send(404, {"Content-Type": "text/plain"}, b"no")
        elif p == "/to-priv": self.send(302, {"Location": "http://priv.test/x"})
        elif p == "/to-file": self.send(302, {"Location": "file:///etc/passwd"})
        elif p == "/to-ok": self.send(301, {"Location": "/ok"})
        elif p == "/stall":
            self.send_response(200); self.send_header("Content-Type", "text/plain")
            self.end_headers(); self.wfile.flush(); time.sleep(4)
        elif p.startswith("/loop"):
            HITS.append(p); self.send(302, {"Location": "/loop" + str(len(p))})
        elif p == "/drip":
            self.send_response(200); self.send_header("Content-Type", "text/plain")
            self.end_headers()
            try:
                for _ in range(40): self.wfile.write(b"x"); self.wfile.flush(); time.sleep(0.1)
            except OSError: pass
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
PORT = srv.server_address[1]

PUB = "93.184.216.34"
NAMES = {"pub.test": [PUB], "priv.test": ["10.0.0.5"],
         "mixed.test": [PUB, "127.0.0.1"], "ownmapped.test": ["::ffff:8.8.8.8"], "v6mapped.test": ["::ffff:10.0.0.5"]}
real_gai, real_cc = socket.getaddrinfo, socket.create_connection
calls = {"gai": [], "cc": []}
def gai(host, port, *a, **k):
    calls["gai"].append(host)
    if host in NAMES:
        return [(socket.AF_INET6 if ":" in ip else socket.AF_INET, 1, 6, "", (ip, port))
                for ip in NAMES[host]]
    return real_gai(host, port, *a, **k)
def cc(addr, *a, **k):
    calls["cc"].append(addr)
    if addr == (PUB, 80): return real_cc(("127.0.0.1", PORT), *a, **k)
    raise OSError("stub: no real network")
socket.getaddrinfo, socket.create_connection = gai, cc

# --- S: a real stackoverflow.com question URL (#3837). The guards
# (scheme, port, host, address screen) must let it through; the live
# fetch of it ends in "HTTP 403" from the site (checked by hand), not
# in a guard. There is no host allowlist in this fetcher.
SO = "https://stackoverflow.com/questions/35430584/how-to-read"
NAMES["stackoverflow.com"] = [PUB]
sc, sh, sp, spath = f.check_url(SO)
check("S1 stackoverflow URL passes check_url",
      (sc, sh, sp, spath) == ("https", "stackoverflow.com", 443, "/questions/35430584/how-to-read"),
      (sc, sh, sp, spath))
check("S2 stackoverflow host passes the address screen",
      str(f.resolve(sh, sp, set())) == PUB)
NAMES["stackoverflow.com"] = ["10.0.0.5"]
check("S3 same host on a private address IS refused (screen is live)",
      refused(SO, "address not allowed")[0])
del NAMES["stackoverflow.com"]

# --- G: address guards (real getaddrinfo on numeric forms, no DNS)
for u in ["http://127.0.0.1/", "http://2130706433/", "http://0x7f.0.0.1/",
          "http://0177.0.0.1/", "http://[::ffff:127.0.0.1]/", "http://10.1.2.3/",
          "http://169.254.169.254/", "http://[::1]/", "http://0.0.0.0/",
          "http://100.64.0.1/", "http://[64:ff9b::808:808]/",
          "http://[2002:808:808::1]/", "http://[2001::1]/", "http://224.0.1.1/",
          "http://v6mapped.test/"]:
    ok, out = refused(u, "address not allowed")
    check("G1 blocked address: " + u, ok, out)
ok, out = refused("http://8.8.8.8/", "address not allowed", own={ipaddress.ip_address("8.8.8.8")})
check("G2 own public address refused", ok, out)
ok, out = refused("http://mixed.test/", "address not allowed: 127.0.0.1")
check("G3 every address checked (public + loopback)", ok, out)
ok, out = refused("http://ownmapped.test/", "address not allowed", own={ipaddress.ip_address("8.8.8.8")})
check("G4 own address as ::ffff: mapped refused", ok, out)

# --- U: URL guards
for u, w in [("file:///etc/passwd", "scheme"), ("ftp://pub.test/", "scheme"),
             ("gopher://pub.test/", "scheme"), ("javascript:alert(1)", "scheme"),
             ("http://pub.test:8080/", "port"), ("https://pub.test:80/", "port"),
             ("http://u:p@pub.test/", "user:pass"), ("http://pub.test\\@x/", "bad char"),
             ("http:///x", "no host")]:
    ok, out = refused(u, w)
    check("U1 refused %s (%s)" % (u, w), ok, out)

# --- R: one lookup, connect to the checked IP, proxies ignored
NAMES["rebind.test"] = [PUB]
orig = gai
def rebinding(host, port, *a, **k):
    r = orig(host, port, *a, **k)
    if host == "rebind.test": NAMES["rebind.test"] = ["127.0.0.1"]
    return r
socket.getaddrinfo = rebinding
calls["gai"].clear(); calls["cc"].clear()
os.environ["HTTP_PROXY"] = os.environ["http_proxy"] = "http://10.9.9.9:3128"
try:
    m, t = f.fetch("http://rebind.test/ok", own=set())
    got = (calls["gai"].count("rebind.test"), calls["cc"], t)
except f.Refused as e:
    got = str(e)
check("R1 one lookup, connects to checked IP (rebinding)",
      isinstance(got, tuple) and got[0] == 1 and got[1] == [(PUB, 80)], got)
check("R2 proxy env ignored", isinstance(got, tuple) and ("10.9.9.9", 3128) not in got[1], got)
socket.getaddrinfo = gai

# --- F: fetching
try:
    m, t = f.fetch("http://pub.test/ok", own=set()); got = (m, t)
except f.Refused as e:
    got = str(e)
check("F1 text/html fetched and decoded", isinstance(got, tuple) and got[1] == "hi é"
      and got[0]["hops"] == [{"url": "http://pub.test/ok", "ip": PUB}], got)
try:
    m, t = f.fetch("http://pub.test/md", own=set()); got = (m["type"], t)
except f.Refused as e:
    got = str(e)
check("F1b text/markdown accepted", got == ("text/markdown", "# Hi"), got)
check("F1c Accept asks for markdown first", f.ACCEPT.startswith("text/markdown"), f.ACCEPT)
for path, w, name in [("/png", "content type", "F2 image refused"),
                      ("/big", "over 1000000", "F3 size cap"),
                      ("/gz", "encoded", "F4 compressed body refused"),
                      ("/404", "HTTP 404", "F5 non-200 refused"),
                      ("/to-priv", "address not allowed: 10.0.0.5", "F6 redirect to private refused"),
                      ("/to-file", "scheme", "F7 redirect to file: refused"),
                      ("/loop", "more than 3 redirects", "F8 redirect limit")]:
    ok, out = refused("http://pub.test" + path, w)
    check(name, ok, out)
check("F8b redirect limit: exactly 4 requests made", len(HITS) == 4, HITS)
try:
    m, t = f.fetch("http://pub.test/to-ok", own=set()); got = (len(m["hops"]), t)
except f.Refused as e:
    got = str(e)
check("F9 relative redirect followed, hops logged", got == (2, "hi é"), got)
f.DEADLINE = 1.0
t0 = time.monotonic(); ok, out = refused("http://pub.test/drip", "")
dt = time.monotonic() - t0
check("F10 total deadline (slow drip)", ok and dt < 2.5 and ("deadline" in out or "timed out" in out), (out, dt))
t0 = time.monotonic(); ok, out = refused("http://pub.test/stall", "")
dt = time.monotonic() - t0
check("F11 total deadline (server stalls)", ok and dt < 2.5, (out, dt))
f.DEADLINE = 20.0

# --- O: own addresses, fail closed
own = f.own_addresses()
check("O1 own addresses include loopback", ipaddress.ip_address("127.0.0.1") in own, own)
keep = f.IP_BINS; f.IP_BINS = ["/nonexistent/ip"]
try:
    f.own_addresses(); got = "no error"
except f.Refused as e:
    got = str(e)
check("O2 no address list -> refused (fail closed)", "cannot list own addresses" in got, got)
f.IP_BINS = keep

# --- C: command line
socket.getaddrinfo, socket.create_connection = real_gai, real_cc
r = subprocess.run([sys.executable, "-I", S], capture_output=True, text=True)
check("C1 no URL -> exit 2 + usage", r.returncode == 2 and "fetch-url-safely URL" in r.stderr, r)
r = subprocess.run([sys.executable, "-I", S, "http://127.0.0.1/"], capture_output=True, text=True)
try: e = json.loads(r.stderr.strip().splitlines()[-1])
except (ValueError, IndexError): e = {}
check("C2 refused -> exit 1, JSON error, empty stdout",
      r.returncode == 1 and e.get("ok") is False and r.stdout == "", r)

print("---"); print("passed %d, failed %d" % (P[0], F[0]))
sys.exit(1 if F[0] else 0)
EOF
