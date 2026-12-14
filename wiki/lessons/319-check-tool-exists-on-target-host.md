# Lesson: check a tool exists on the target host before asking the user to run it (#319)

I asked the user to "run gsu on VPS2". gsu was only ever installed on the builder server, and the user did not even have an ssh alias for VPS2, so the step could not be done. A read-only probe (`ssh vps2-ro 'command -v gsu'`) would have shown this in seconds. Better still: reuse a path that already has the access (here the deploy-fleet workflow, approved with one tap) before asking the user for hands-on steps.

Same day, same root cause: I asked "tap when the gsu step is done" on #293 and #296 with no plan in `sudo-plans/`, and the installed gsu (v11) was older than the one the next step needs (v13). The user tapped "Ran gsu", and nothing had run.

Check: for every command I hand the user, I have run `command -v TOOL` (and checked its version) on that same host, the plan file it reads exists, and I have said how they reach the host.
