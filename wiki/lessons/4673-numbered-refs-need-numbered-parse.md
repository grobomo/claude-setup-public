# Lesson: a parser that flattens a numbered list cannot check refs to its numbers; keep the numbers (#4673)
Topics: claims testing

split() in tools/claim_gate.py turned "1. X" into the token X, so "(evidence 2)" with no entry 2 could not be checked. Parse the numbers where refs point at them.
