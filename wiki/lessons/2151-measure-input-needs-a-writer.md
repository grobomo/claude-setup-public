# Lesson: a reader tool is not done until something writes its input (#2151)
Topics: general testing

phase5-measure shipped (#1804) reading a file nobody wrote, so the clean-day gate could not run. Found only when a how-to page was written (#2149). Check: for every tool that reads a file, `grep` for the unit that writes it; the test seeds the sources and runs the reader on the export, so a dropped event kind changes a count.
