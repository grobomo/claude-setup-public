# Lesson: a folded job maps its tool's "skipped" exit code to 0 (#2593)
Topics: deploy-and-services

snap-live-app exits 3 when it skips (no browser, low RAM). A systemd oneshot unit would show that as failed; a clock job's nonzero exit is a pain line every 30 min. The job script maps 3 to 0 and passes other codes through; the test stubs the tool with exits 0, 3 and 1. Also: MemoryMax from the old .service is not carried over; the tool's own 310 s subprocess timeout and the json timeout bound it.
