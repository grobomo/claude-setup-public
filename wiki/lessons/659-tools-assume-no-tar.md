# Lesson: a tool must not assume an archiver like tar exists on every worker (#659)

`tools/run-mutation` copied the tree with `tar | tar`; a worker without tar failed with "needs tar". The fix uses only `git ls-files -z | xargs -0 cp -a --parents`: cp and xargs come with coreutils and findutils, present wherever git is. Prefer one path built on the base tools over a tar-then-cp fallback: the fallback would never be exercised.

Check: run the tool with a PATH that lacks tar (tests/test_run_mutation.sh does) and see it still works.

Source: cp(1) `--parents` and `-t`, https://www.gnu.org/software/coreutils/manual/html_node/cp-invocation.html
