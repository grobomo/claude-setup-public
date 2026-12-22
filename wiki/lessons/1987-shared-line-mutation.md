# Lesson: when two call sites share an identical line, a test on one site cannot guard the other, and a mutation must anchor on a unique neighbor line (#1987)
Topics: testing deploy

deploy-main runs installers from two places with the same command line. Only the re-run site had a test that checked arguments, so putting "install" back at the new-unit site went unseen. tools/run-mutation needs OLD to occur once: mutate next to a unique line (here `a=install` after the WARN line) instead of the shared one.
