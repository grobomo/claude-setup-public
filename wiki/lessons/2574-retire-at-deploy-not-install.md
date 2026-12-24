# Lesson: a cleanup that only an installer runs never reaches a host that only deploys (#2574)
Topics: deploy-and-services

The fold list retired-units.d was read only by the installers, but the manager host gets merges through tools/deploy-main, which never runs them. So folded timers stayed installed. Rule: when a list drives a cleanup, check every path that applies main to a host (install and deploy), and give the cleanup one shared, idempotent script that each path calls.
