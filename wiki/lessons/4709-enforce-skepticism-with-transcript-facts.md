# Lesson: enforce "be skeptical" by reading which tools ran, not by asking a judge about the words (#4709)
Topics: workers testing
<!-- Index: Lesson: enforce skepticism with transcript facts (#4709) -->

A text-only judge cannot tell "you're right" after a check from "you're right" with no check: both read the same. The Stop hook can read the transcript, so the rule became two deterministic checks (`skeptic-check.py`, decision 0335): agreement words with no checking tool call after the user's chat, and a web-based recommendation without "Checked:" and "Dissent:" lines. Pair a "prove it" rule with a "weigh the other side" rule (Dissent:), or the fix teaches the model to doubt everything, and the user asked for the opposite too.

Check: `bash modules/claude/continuous-work/tests/test_skeptic_check.sh`; a mutation that removes the tool-call test fails 8 of 23 checks.
