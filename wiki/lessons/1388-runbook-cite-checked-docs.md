# Lesson: fetch each vendor's revoke page before writing a runbook, and mark what is untested (#1388)
<!-- Index: Lesson 1388: fetch vendor revoke docs, mark what is untested -->

Topics: security

Revoke steps differ per cloud: AWS has two layers (stop new sessions, then revoke live ones), Azure and GCP cannot revoke issued tokens. Fetching the official pages showed this (and that GCP's delete page says nothing about undelete). **Lesson:** state the token tail per cloud and say plainly that the throwaway test is still open.
