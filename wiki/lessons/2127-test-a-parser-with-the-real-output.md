# Lesson: test a parser of another tool's output with lines copied from a real run, not a stub format (#2127)
Topics: testing general

The daily reflection (#2120) picked "doubted" evidence lines with `startswith("evidence says")`. Its test fed it a made-up line in exactly that form, so it passed. The real line, from tools/check-claims inside tools/claim_gate.py, is `  - check-claims refused: refused: evidence says no: ...`, so the filter never matched live and the post failed for three days.

- Rule: when code parses another tool's stderr, copy a line from a real run into the test, and match with a search (regex) rather than a prefix: wrappers add prefixes.
- Related: a line the post writes about itself ("Facts only: the gate refused ...") is a claim too. Put the same line first in the kept evidence file, so the gate passes it as a whole-line copy (#2101) with no model call.
