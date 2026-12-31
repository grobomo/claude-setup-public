# Lesson: a page that must name every role should read the role list from site.yml, not keep its own (#4404)
Topics: wiki-and-docs testing

The terms page lists what step 10 changes as root. The test reads the roles of the first play of `modules/vps-builder/site.yml` and requires a line ending in `[ROLE]` for each, so a new role fails the local run (conf `terms-root-roles-1199.conf`) until the page names it. Also: a role that the part 5 run skips (deploy account) or that the example inventory leaves empty (claude-ro, workers, heartbeat, time zone) still gets a line that says "does nothing here".
