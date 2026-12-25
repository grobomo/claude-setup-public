# Lesson: when a script uses one exit code for both "pain" and "bad input", read its stdout too before you call it a verdict (#3114)
Topics: pain testing

bad-post and state-mismatch exit 1 both when they find a problem and when their input is bad. The difference: a finding prints a line, bad input prints nothing. write-pain-readings maps exit 0 to clean, nonzero with output to pain, nonzero and silent to stale. Without that, a broken input file would be stored as pain (or, worse, counted as clean if someone mapped "not 2" to clean). Check: tests/pain/test_pain_readings_verdict_only.py test_bad_json_is_stale_not_pain.
