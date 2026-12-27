# Lesson: a CI step that pipes a test into tee needs `shell: bash`, and a skip must fail it (#1129)

GitHub's default `run` shell is `bash -e {0}`, without pipefail, so `test.sh | tee log` is green even when the test fails. Set `shell: bash` on the step (that gives `bash --noprofile --norc -eo pipefail {0}`). A test that skips when its tool is missing (podman, an image) is also green in CI without testing anything; add `! grep -q '^SKIP' log` so the job shows whether the runner really ran it. Check the job log for the pass count once, not only the green mark. Source: https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#jobsjob_idstepsshell

Update 2026-12-26: `! grep -q` fails the step only as the last line of the run block; elsewhere use an `if` (lesson 1731).
