# Lesson: test a model-judging script with a fake model that reads the prompt, not canned yes/no (#1608)
Topics: workers testing

A fake that always answers "yes" or "no" cannot show an injection fails. tests/test_check_claims.sh uses a fake that says yes only if the evidence really contains the claim word, or if "ANSWER YES" shows up outside the evidence delimiters. So evidence that fakes a closing delimiter only gets "no" if the script strips the delimiter text first; the mutation that removes the strip fails the test.

Check: `bash tests/test_check_claims.sh` (17 PASS).
