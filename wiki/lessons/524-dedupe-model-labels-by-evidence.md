# Lesson: dedupe model output by evidence, not by the label it chose (#524)

The weekly RCA review asks a model to name cause classes. Next week the same pages may come back as "race" or "race condition". A card title check ("no repeat card if one is open") then fails once the first card is closed, and the board gets a duplicate every week. Key the "already proposed" memory on the input pages (RCA file names) that the plain code validated, not on the model's class name.

Also: validate model output in code (pages must exist, count distinct pages) so a made-up or repeated page cannot reach the threshold.

Check: `sh modules/monitoring/review-rcas/tests/test_review_rcas.sh`, case "second week, same pages".
