# Lesson: a "never does X" test must give the code a real chance to do X (#366)

The type labeller must never relabel an issue that already has a type. The first test checked that typed issues got no edit, and it passed. A mutation that deleted the guard also passed: the fake model never named a typed issue and no keyword matched its title, so the code had no reason to touch it with or without the guard. After the typed issue got a title with a keyword and the fake answer named it, the same mutation failed 4 checks.

A negative test ("never overwrites", "never deletes") only proves something if the input would trigger the forbidden action when the guard is gone. Build the input to tempt the code, then delete the guard and watch the test fail.

Check: for each guard, delete it (one-line sed on a copy) and run the tests; the test named after that guard must be among the failures.
