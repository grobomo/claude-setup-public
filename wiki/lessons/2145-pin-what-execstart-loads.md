# Lesson: a steps file that pins a unit must also pin every file its ExecStart loads at run time (#2145)
Topics: deploy-and-services

The card asked to pin only the installer and the unit draft, but the unit runs `/opt/claude-setup/modules/pain/responder.py`, which imports spool.py and verify.py, reads catalog.json, allowlist.txt and runbooks/, and loads ../hub/client_env.py. Pinning only the unit would leave a service that fails on start. Check: list the imports and `os.path.join(HERE, ...)` reads of the entry point before writing the gsu-file lines.
