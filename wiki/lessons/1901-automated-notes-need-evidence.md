# Lesson: every automated note that states a result needs an Evidence: line, and a test that runs it through the real gate (#1901)
Topics: testing
<!-- Index: Lesson 1901: automated notes need Evidence || claim gate (#1607) refused run-live-checks pass notes -->

The evidence gate (#1607) refused "Live check passed" notes after deploy, so cards got no note and the log only said "note refused". The tool's own test used a fake say that never ran the gate. Rule: a poster that says "passed" saves its output (claim_gate.kept_dir) and cites it as Evidence:; its test pipes the note through claim_gate.require. Router and service voices are exempt; write-qa-notes already cites evidence.
