# Lesson: check a tool exists on the target host before asking the user to run it (#319)

I asked the user to "run gsu on VPS2". gsu was only ever installed on the builder server, and the user did not even have an ssh alias for VPS2, so the step could not be done. A read-only probe (`ssh vps2-ro 'command -v gsu'`) would have shown this in seconds. Better still: reuse a path that already has the access (here the deploy-fleet workflow, approved with one tap) before asking the user for hands-on steps.

Check: for every command I hand the user, I have run `command -v TOOL` on that same host, and I have said how they reach the host.
