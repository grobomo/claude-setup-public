"""The one report a worker run ends with (#4519, part of #1728).

Shared by modules/runner/run-task and tools/route-start (--json-schema),
and read back by tools/route-cards-to-workers (structured_output). One
copy, so the writer and the reader cannot drift apart.
"""
HANDOFF_SCHEMA = {
    "type": "object",
    "properties": {
        "status": {"type": "string", "enum": ["done", "continue", "blocked"]},
        "summary": {"type": "string"},
        "pain": {"type": "string"},
        "questions": {"type": "array", "items": {"type": "string"}},
    },
    "required": ["status", "summary"],
}


# #4832 (part of #1728): the session handoff has four fixed fields, so a
# restart resumes where the last session stopped. A missing or empty field
# is refused: the file is not written or shown as a handoff.
HANDOFF_FIELDS = (
    ("current task", "the task line: what was being done"),
    ("open ask", "newest user message, verbatim, with its time"),
    ("last finding", "what the last step showed, with the kept file path"),
    ("next command", "the exact command to run first"),
)


def parse_handoff(text):
    """'Key: value' lines -> dict (keys lower case)."""
    out = {}
    for line in str(text).splitlines():
        k, sep, v = line.partition(":")
        if sep and k.strip().lower() in dict(HANDOFF_FIELDS):
            out[k.strip().lower()] = v.strip()
    return out


def handoff_problems(fields):
    """List of problems; [] = the handoff is complete."""
    return ["field '%s' is missing or empty" % k
            for k, _ in HANDOFF_FIELDS if not str((fields or {}).get(k, "")).strip()]


def format_handoff(fields):
    """The file text, one line per field (newlines in a value become spaces)."""
    return "".join("%s: %s\n" % (k, " ".join(str(fields[k]).split())) for k, _ in HANDOFF_FIELDS)


if __name__ == "__main__":  # handoff_schema.py --check FILE: exit 1 + reasons
    import sys
    try:
        with open(sys.argv[2], encoding="utf-8", errors="replace") as f:
            probs = handoff_problems(parse_handoff(f.read()))
    except (IndexError, OSError):
        probs = ["no readable file"]
    for p in probs:
        print(p)
    sys.exit(1 if probs else 0)
