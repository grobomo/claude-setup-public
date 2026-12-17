# Lesson: check every claim in a howto against the code before saving (#1093)

I first copied "canary, then 10%, then 100% via serial" from the plan into the howto. site.yml has no `serial`: the plan's design was not built. A grep found it before the PR.

Check: for each behavior a howto states, grep the code for it (here `grep -n serial site.yml`). Say "not built yet" when it is only planned.
