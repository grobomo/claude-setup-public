"""Stored rules from corrections (#4218, part of #1728, RCA 0057).

When the user corrects Claude (or Claude spots its own mistake), the
lesson is stored as one entry in correction-rules.md and loaded into
the receptionist prompt later. Pure file I/O, no GitHub calls.

Entry format (one per "## Rule" block):
  ## Rule
  - Wrong: what was wrong
  - Rule: the rule
  - Source: card or item it came from
  - Time: when
  - Enforcer: a test path, or "none yet: why"

add_rule(path, wrong, rule, source_item, time, enforcer=None) -> bool
  True if written; False for a duplicate (same rule text after
  lower-casing and collapsing white space) or an empty rule.
load_rules(path) -> prompt text ("" if no rules or no file).
"""
import os
import re

HEADER = (
    "# Correction rules\n"
    "<!-- Index: Correction rules || rules stored from user"
    " corrections (#4218) -->\n\n"
    "Written by correction_rules.add_rule; one entry per rule.\n"
)
DEFAULT_ENFORCER = "none yet: no automatic check written"


def _norm(text):
    return re.sub(r"\s+", " ", text or "").strip().lower()


def _one_line(text):
    # a value must stay on one line, or it could forge a new field
    return re.sub(r"\s+", " ", text or "").strip()


def _entries(path):
    """List of dicts (Wrong, Rule, Source, Time, Enforcer)."""
    try:
        with open(path, encoding="utf-8") as f:
            text = f.read()
    except OSError:
        return []
    out = []
    for block in re.split(r"(?m)^## Rule\s*$", text)[1:]:
        e = {}
        for m in re.finditer(r"(?m)^- (Wrong|Rule|Source|Time|Enforcer): (.*)$", block):
            e.setdefault(m.group(1), m.group(2).strip())
        if e.get("Rule"):
            out.append(e)
    return out


def add_rule(path, wrong, rule, source_item, time, enforcer=None):
    rule = _one_line(rule)
    if not rule:
        return False
    if any(_norm(e["Rule"]) == _norm(rule) for e in _entries(path)):
        return False
    entry = (
        "\n## Rule\n"
        "- Wrong: %s\n- Rule: %s\n- Source: %s\n- Time: %s\n- Enforcer: %s\n"
        % (_one_line(wrong), rule, _one_line(source_item), _one_line(time),
           _one_line(enforcer) or DEFAULT_ENFORCER)
    )
    new = not os.path.exists(path) or os.path.getsize(path) == 0
    with open(path, "a", encoding="utf-8") as f:
        f.write((HEADER if new else "") + entry)
    return True


def load_rules(path):
    es = _entries(path)
    if not es:
        return ""
    lines = ["Rules from past corrections (follow them):"]
    for e in es:
        lines.append("- %s (wrong before: %s; %s)" % (
            e["Rule"], e.get("Wrong", ""), e.get("Source", "")))
    return "\n".join(lines) + "\n"
