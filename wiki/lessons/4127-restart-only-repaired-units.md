# Lesson: after repairing a unit, restart only what you repaired, so a real failure loop stays visible (#4127)
Topics: systemd

A failed .path unit stops watching until it is restarted (systemd.path(5)). deploy-main now runs reset-failed and start only for the .path whose .service it just restored. A blanket "restart every failed .path" would also hide a trigger-limit loop, which should stay failed and be seen (RCA 0047, option B rejected).
