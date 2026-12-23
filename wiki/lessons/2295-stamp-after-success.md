# Lesson: stamp a producer's last run only after its output is renamed into place (#2295)
Topics: workers testing

tools/fill-pain-inputs keeps one last-run stamp per input. If the stamp were touched before the write, a failing producer would look fresh and the old file would stay for a whole max-age. So the stamp is touched last, after the rename, and a failure leaves it old: the next tick retries. The mutation "file present, no stamp counts as fresh" slipped past the first test set; only a test with a file and no stamp caught it.

Check: for each "is it fresh" test, write a case for each half of the condition (file, stamp), then mutate each half.
