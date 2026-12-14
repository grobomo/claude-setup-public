# Lesson: a worker cannot push a change under .github/workflows; plan CI wiring as a manager step (#337)

Card #337 said "wire the tests into CI". The push was rejected: "refusing to allow a Personal Access Token to create or update workflow ... without `workflow` scope". Worker tokens are fine-grained, contents + pull requests only (plan vps2-workers.md item 10); the push error itself names the missing permission (`workflow` scope) for any file in `.github/workflows/`. `.github/` is also a protected path (CODEOWNERS), so it could never self-merge anyway.

What to do: keep the workflow edit out of the commit (`git checkout origin/main -- .github/workflows/FILE`), put the exact YAML in the PR body, and say the manager must apply it. Prove the test some other way in the meantime and say how.

Also seen: rootless podman on this server cannot execute any script inside a container (even `#!/bin/sh` fails with "required file not found", rc 127), so a root-only container test cannot run here either. Do not work around a host exec policy; test the logic as your own user with paths pointed at a scratch dir, and leave the root/ssh parts to CI.

Check: before planning, `git log --oneline -- .github/workflows | head` shows who changes workflows (here: never a worker).
