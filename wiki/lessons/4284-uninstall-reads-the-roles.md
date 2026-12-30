# Lesson: derive the Uninstall package list from the role files, not from a copy (#4284)
Topics: testing wiki-and-docs

The quickstart Uninstall test read only the guide's step 5b list, so a package added by a step 10 role (dnf-plugins-core) was never checked. The test now parses the fixed names of the `ansible.builtin.dnf` tasks in three role files and fails when a name is neither removed by an Uninstall box nor named on the Stays line.

Check: a hand-run test is sandboxed and drops its arguments (hermetic header); use `RUN_LOCAL_TESTS_SANDBOX=1` to pass a copied roles dir as third argument.
