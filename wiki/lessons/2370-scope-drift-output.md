# Lesson: a drift report must default to what is deployed, with a flag for the rest (#2370)
Topics: tools testing

994 MISSING lines hid 16 real DRIFT lines. Default to the scope that was meant to be deployed, end with one "skipped N" line so nothing is silently hidden, and keep the full list behind --all.
