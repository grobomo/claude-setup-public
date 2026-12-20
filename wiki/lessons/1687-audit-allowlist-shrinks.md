# Lesson: an audit with a failing-on-stale allowlist forces the debt to shrink (#1687)
Topics: testing

Seed the allowlist with today's failures so the audit is green, then fail on a stale line too. Fixing a tool without deleting its line breaks the build, so progress is recorded in the same PR.

**Lesson:** a grep audit must skip full-line comments, or prose that mentions the command is flagged.
