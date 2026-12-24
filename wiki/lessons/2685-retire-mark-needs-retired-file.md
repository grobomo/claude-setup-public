# Lesson: marking a timer "retire" in the inventory does nothing on a host until a retired-units.d file tells the installer to disable it (#2685)
Topics: deploy-and-services testing

role-agent-ci and watch-ci-failures were marked retire in wiki/inventory/timers.tsv (#1889), but the installer only disables units listed in modules/claude/continuous-work/retired-units.d. A host that still had them would keep running them. tests/test_retired_units_ci_timers.sh now ties the inventory mark to the file. A mutation that empties or deletes either file fails it.
