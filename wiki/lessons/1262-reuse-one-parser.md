# Lesson: pull a shared subprocess call into one helper before a second caller needs it (#1262)

Topics: comms-app shell-and-scripts

The tap-to-summarize route and the chat web turn both run the same fetcher and summarizer. One `summarize_url()` now parses the output, so the SUSPECT flag cannot differ between the two paths. Test the second caller with a fake binary, and test the failure path too (fetcher refuses: the model must not run, the cap must still count).
