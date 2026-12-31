# Lesson: never send a step's output to /dev/null when its failure must be explained (#4491)
Topics: testing

Keep the output in a variable and print its tail on FAIL. Test it with a fake command that prints a marker and fails.
