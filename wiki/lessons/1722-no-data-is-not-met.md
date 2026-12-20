# Lesson: an acceptance check must fail on a metric it could not measure (#1722)
Topics: testing

A check that only fails on "bad" values passes when nothing was measured. Treat no data as not met, and give an explicit, named, printed exemption (--allow-no-data NAME) for the rare accepted case. Changing this also breaks fixtures that relied on null rows: give them real values.
