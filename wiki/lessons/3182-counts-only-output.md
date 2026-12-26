# Lesson: a held-out check leaks through its output, so print counts only (#3182)
Topics: pain

Send sensor stdout and stderr to /dev/null and print one fixed-format line. Treat every error (bad JSON, missing sensor, timeout) as a plain fail, never as a message that names the scenario. Test it with a no-leak assertion on fixture names.
