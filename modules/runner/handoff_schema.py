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
