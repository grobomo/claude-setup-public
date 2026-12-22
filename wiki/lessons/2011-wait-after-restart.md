# Lesson: Type=simple "active" means started, not ready; a check right after restart must wait for the thing it tests (#2011)
Topics: testing
<!-- Index: Lesson: wait for readiness after systemctl restart (#2011) -->

`systemctl restart` on a Type=simple unit returns when the process starts, before hub.py binds its socket. A live check that only tests `is-active` then connects raced and failed on a working hub (gsu run step 13). Wait for the artefact (`[ -S SOCK ]`, bounded, short sleeps) and print a distinct FAIL on timeout.
