# Lesson: every symptom the app shows needs a watchdog alarm from the same reader (#4989)
Topics: deploy-and-services

The app said "router quiet since 16:46" but the watchdog only alarmed on causes, so the user saw it first. Put the symptom check in a shared module both import (one reader, one threshold), and test that both give the same text for the same row. Alert on symptoms; quote the cause in the message for diagnosis.
