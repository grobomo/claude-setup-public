# Lesson: a sensor cannot tell a stale file from a fresh one, so the caller must check mtime (#2300)
Topics: deploy-and-services testing

Sensors read an input file and judge its content; an old file with a healthy-looking body makes "pain gone" look true. verify.py checks the mtime (missing, older than max, future-dated) before it runs the sensor. Test the boundary with an injected clock (`now=`), not sleeps, and mutate each comparison.

Check: bash tests/test_pain_verify_inputs.sh
