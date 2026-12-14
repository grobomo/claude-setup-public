# Lesson: back up before a mutation test with git, not /tmp (#403)

I mutated two files for a mutation test and "backed them up" with `cp f /tmp/x.bak`. /tmp/x.bak already existed, owned by someone else, so the cp failed. The restore step then copied that foreign file over the router (1200 lines lost). `git checkout FILE` restored it, and I reapplied my edit.

Also: a hook test run from a `claude -p` session sees "headless" and skips every block (the hook walks parent processes). Run such tests detached: `setsid -f bash -c "bash test.sh > OUT"`.

Check: before the mutation, commit or `git stash`; restore with `git checkout FILE`. Finish with `git diff --stat`: it shows any surprise.
