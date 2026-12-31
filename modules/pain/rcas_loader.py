"""Merge modules/pain/rcas.d/NNNN.json: one file per wiki/rca page (#4480).

Each file holds that RCA's catalog row ("catalog"), its hand-written signal
and expected case ("signal", "expect") and its owner ("owner"). One file per
RCA means two RCA PRs never edit the same lines (wiki/rca/0056).
Use: sys.path.insert(0, ".../modules/pain"); import rcas_loader.
"""
import glob, json, os, re

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "rcas.d")
NAME = re.compile(r"^\d{4}\.json$")


def rows(d=None):
    """{"0001": the whole file, ...} sorted by number."""
    d = d or DIR
    out = {}
    for p in sorted(glob.glob(os.path.join(d, "*.json"))):
        b = os.path.basename(p)
        if not NAME.match(b):
            raise ValueError("bad file name in rcas.d: " + b)
        with open(p) as f:
            out[b[:4]] = json.load(f)
    return out


def catalog_rcas(d=None):
    return {n: r["catalog"] for n, r in rows(d).items()}


def signals(d=None):
    """The old rca-signals.json "rcas" map: {n: {"signal":..., "expect":...}}."""
    return {n: {"signal": r["signal"], "expect": r["expect"]} for n, r in rows(d).items()}


def owners(d=None):
    return {n: r["owner"] for n, r in rows(d).items()}


def catalog(path=None, d=None):
    """catalog.json with its "rcas" map filled from rcas.d."""
    path = path or os.path.join(os.path.dirname(DIR), "catalog.json")
    with open(path) as f:
        c = json.load(f)
    c["rcas"] = catalog_rcas(d)
    return c
