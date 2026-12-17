# tools/local-tests.d: which local tests run for which files

`tools/run-local-tests` reads every `*.conf` here (sorted). One line:
`PATH-PREFIX<TAB>COMMAND`, run from the repo root, each command once.
Only tests that are safe on a real server: no root, no sshd changes.
Root/container tests (ssh, sudo-window root, openscap) run in CI only.

Adding a test: create a NEW file named after it, e.g.
`my-tool.conf`. Do not append to an existing file: two PRs that
touch the same file conflict on GitHub (decision 0065). The area
files (`router.conf`, `board.conf`, ...) hold the older lines.

New test = new conf file, never append (#977). Even one more
test in an area already covered gets its own file, e.g.
`comms-app-status-row.conf` for one comms-app test file.

Every change (#773): a line that starts with a TAB (empty prefix)
matches every path. `shellcheck-all-773.conf` uses it, so every PR
(and the local-tests CI job) lints every tracked shell file.
