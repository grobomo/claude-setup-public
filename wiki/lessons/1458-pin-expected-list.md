# Lesson: pin a security list in the test, and fail on extras too (#1458)
Topics: testing security

A test that greps for a few items lets a dropped line go unnoticed. Keep the full expected list in the test, compare both ways (missing and extra), and print the name. Prove it with a mutant copy of the file.
