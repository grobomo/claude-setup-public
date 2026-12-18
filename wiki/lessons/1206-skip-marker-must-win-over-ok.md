# Lesson: a skipped doc step must not also print "ok" (#1206)

The first runner printed "ok block N" after a skipped block too, so a CI log looked as if the real-VPS step had run. A mutation on that one line showed the test missed it until it counted the ok lines. Report skipped and run blocks differently, and test the count.
