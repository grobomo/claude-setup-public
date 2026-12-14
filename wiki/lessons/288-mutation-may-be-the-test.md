# Lesson: a mutation that "survives" may be your test, not the code (#288)

I deleted the check that refuses a swap when live files differ from main. All tests still passed, because the code failed later for another reason (the clone was already removed) and the test only checked "exit 1, nothing moved". Fix: assert the specific refusal message (`STOP: live files differ`), then the same mutation fails. Check: for each guard, a test must name the guard's own message, not just a failing exit code.
