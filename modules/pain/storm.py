"""Pain grouping, storm and inhibition (#1794, Phase 3 step 6). Stdlib only.

usage (library): post(call, signal, catalog) -> (status, case, how)
how is merge | group | storm | new. call(method, path, body) -> (status, json).

Rules run before a signal goes to POST /pain, so the hub's one-open-case-per-
fingerprint rule does the merging and the contract needs no new field:
- merge: the fingerprint has an open case: post as is (the hub merges).
- group: kind marked `groupable` in the catalog, and an open case has the same
  kind, the same owner and the same source family (source before the first
  dot): the signal takes that case's fingerprint, so its subject joins that case.
- storm: more than catalog `storm.threshold` cases of one source family opened
  in the last `storm.window_min` minutes: the signal goes to one case of kind
  `storm` (fingerprint "storm|FAMILY"; not in the catalog, so owner manager,
  runbook diagnose-only).
inhibited(cases, case) says why escalation of a case is muted (or None): an
open `hub_down` case mutes every other case; an open storm case mutes the
cases of its family opened in the burst. Cases still open and run; only the
user message waits (diagnose.process takes mute=).
"""


def family(source):
    return (source or "").split(".", 1)[0]


def owner_of(catalog, kind):
    return (catalog["kinds"].get(kind) or catalog["unknown_kind"])["owner"]


def _open(cases):
    return [c for c in cases if c["state"] != "closed"]


def get_cases(call):
    st, out = call("GET", "/cases", None)
    if st != 200:
        raise OSError("cases read failed: %s" % st)
    return out["cases"]


def place(signal, cases, now, catalog):
    """(signal to post, how). Pure: cases and now are passed in."""
    fp, kind, fam = signal.get("fingerprint"), signal["kind"], family(signal.get("source"))
    live = _open(cases)
    if fp and any(c.get("fingerprint") == fp for c in live):
        return signal, "merge"
    row = catalog["kinds"].get(kind) or {}
    if row.get("groupable"):
        want = owner_of(catalog, kind)
        same = [c for c in live if c["kind"] == kind and family(c.get("source")) == fam and c.get("fingerprint")
                and (c.get("owner") or owner_of(catalog, c["kind"])) == want]
        if same:
            first = min(same, key=lambda c: (c["opened_at"], c["id"]))
            return dict(signal, fingerprint=first["fingerprint"]), "group"
    storm = catalog["storm"]
    recent = [c for c in cases if family(c.get("source")) == fam and c["kind"] != "storm"
              and c["opened_at"] >= now - 60 * storm["window_min"]]
    if len(recent) > storm["threshold"]:
        return dict(signal, kind="storm", fingerprint="storm|" + fam), "storm"
    return signal, "new"


def post(call, signal, catalog):
    st, out = call("GET", "/time", None)
    sig, how = place(signal, get_cases(call), out["now"], catalog)
    st, case = call("POST", "/pain", sig)
    return st, case, how


def inhibited(cases, case, catalog):
    live = _open(cases)
    if case["kind"] != "hub_down" and any(c["kind"] == "hub_down" for c in live):
        return "hub_down"
    if case["kind"] != "storm":
        win = 60 * catalog["storm"]["window_min"]
        for s in live:
            if (s["kind"] == "storm" and family(s.get("source")) == family(case.get("source"))
                    and case["opened_at"] >= s["first_ts"] - win):
                return "storm"
    return None


def mute_fn(call, catalog):
    """A mute(case) callable for diagnose.process: reads the cases fresh each time."""
    return lambda case: inhibited(get_cases(call), case, catalog)
