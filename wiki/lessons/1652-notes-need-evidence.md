# Lesson: a tool that posts prose must build its Evidence line when the gate goes live (#1652)
Topics: workers testing

When the evidence gate (#1607) started refusing any result claim without "Evidence:", write-qa-notes (a fixed-text poster, not exempt) was refused for every clean card and its cards stayed due. Every poster of prose needs the gate in its own unit test: build the real output, run it through claim_gate.check, and make the fake gh answer the gate's existence check. Keep the note under 10 lines: fold header lines rather than drop the Evidence line.
