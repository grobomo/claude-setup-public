# Lesson: an evidence collector must print "NOT COLLECTED" for a part it could not read (#1244)

Topics: deploy-and-services

`tools/collect-deploy-evidence` calls `gh` three times. If one call fails, an empty section looks the same as "nothing wrong", and a worker would report a pass from silence (plan label-processes, rule: a gate that did not run never counts as passed).

- Each part that fails prints `NOT COLLECTED (why)` and the tool exits 1; the file is still written.
- When no run names the card, the file says so and shows the newest run of any card, so the worker does not take a stranger's green run as evidence.
- A tool listed under `## Helpers` must be `git add`ed before `tools/lint-processes` passes.
