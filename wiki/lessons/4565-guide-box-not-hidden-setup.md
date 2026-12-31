# Lesson: a step a real phone needs belongs in the guide as a box, not as a hidden setup step in the test runner (#4565)
Topics: testing
<!-- Index: Guide box vs hidden test setup (#4565) || the Termux pkg upgrade moved into the quickstart -->

The runner of #4463 did `pkg upgrade -y` itself before the guide's boxes, so the test passed while a customer on an old Termux got a broken ssh-keygen. Now step 2 of wiki/howto/customer-quickstart.md has the upgrade box, and tools/run-quickstart-termux-steps takes every box under the Android heading. Rule: if the test needs a step the guide does not have, the guide is wrong; test it by a guide copy without the box that must fail.
