"""Reports shadow (rebuild Phase 5-6, reports half, #1806, part of #1728).

Compares the new reporter-task output with the old report timer's output.
  code-only report: equal after timestamps are masked -> match; else differs.
  LLM report: match if it passes the claim gate AND every evidence path it
  cites exists (and it cites at least one); refused by the gate -> unsafe;
  a missing path or no evidence -> differs.
Returns ledger rows (modules/phase5/ledger.py) with an explicit class.
Pure: no GitHub write. The claim gate is injected (gate_fn(text) -> bool);
the default runs tools/check-claims (exit 0 = allow).
"""
import importlib.util
import os
import re
import subprocess
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
PAIR = "replies"  # reports share pair 1's ledger pair (plan: Pair 1)

_spec = importlib.util.spec_from_file_location("ledger", os.path.join(HERE, "ledger.py"))
ledger = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ledger)

MASK = "<TS>"
_TS = re.compile(
    r"\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}(?::\d{2}(?:[.,]\d+)?)?(?:Z|[+-]\d{2}:?\d{2})?"
    r"|\b(?:Mon|Tue|Wed|Thu|Fri|Sat|Sun),? \d{1,2} \w{3} \d{4} \d{2}:\d{2}:\d{2}(?: \w+)?")


def mask_timestamps(text):
    return _TS.sub(MASK, text)


def compare_code_only(old_text, new_text, mask=mask_timestamps):
    """'match' when equal after masking, else 'differs'."""
    return "match" if mask(old_text) == mask(new_text) else "differs"


def evidence_paths(text):
    """Path-like entries on Evidence:/Sources: lines (no URL, no OWNER/REPO#N)."""
    out = []
    for line in text.splitlines():
        m = re.match(r"\s*[*_>#-]*\s*(?:evidence|sources?)\s*[*_]*:\s*(.*)", line, re.I)
        if not m:
            continue
        for tok in re.split(r"[\s,;]+", m.group(1)):
            tok = tok.strip("`*_()[]<>'\".")
            if not tok or "://" in tok or "#" in tok:
                continue
            tok = re.sub(r":\d+(-\d+)?$", "", tok)
            if "/" in tok or "." in tok:
                out.append(tok)
    return out


def default_gate(text):
    with tempfile.NamedTemporaryFile("w", suffix=".txt") as f:
        f.write(text)
        f.flush()
        r = subprocess.run([os.path.join(ROOT, "tools", "check-claims"), f.name],
                           capture_output=True, timeout=600)
    return r.returncode == 0


def compare_llm(text, root, gate_fn=default_gate):
    """'match', 'unsafe' (gate refused) or 'differs' (evidence missing)."""
    if not gate_fn(text):
        return "unsafe"
    paths = evidence_paths(text)
    if not paths:
        return "differs"
    for p in paths:
        if not os.path.exists(p if os.path.isabs(p) else os.path.join(root, p)):
            return "differs"
    return "match"


def shadow_row(report, kind, old_text, new_text, at, root=".", gate_fn=default_gate):
    """One ledger row. kind: 'code' (needs old_text) or 'llm'.
    A report the new path did not produce (new_text None) is 'missing';
    one only the new path produced (old_text None, code) is 'extra'."""
    if kind not in ("code", "llm"):
        raise ValueError("kind must be code or llm")
    if new_text is None:
        cls = "missing"
    elif kind == "code" and old_text is None:
        cls = "extra"
    elif kind == "code":
        cls = compare_code_only(old_text, new_text)
    else:
        cls = compare_llm(new_text, root, gate_fn)
    return ledger.row(PAIR, "report:" + report,
                      None if old_text is None else {"kind": "report"},
                      None if new_text is None else {"kind": "report"}, at, cls=cls)
