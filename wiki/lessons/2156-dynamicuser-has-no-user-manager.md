# Lesson: a DynamicUser system unit cannot run systemctl --user; hand the request to a user job (#2156)
Topics: deploy-and-services
<!-- Index: Lesson 2156: DynamicUser has no user manager || restart-unit design -->

A dynamic user has no user manager and the units to restart belong to the main user. The responder writes a request file (validated unit name); a timer of the main user restarts it. No new root rights, and the sensor still judges "fixed" (#1785).
