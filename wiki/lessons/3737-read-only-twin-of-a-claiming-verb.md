# Lesson: to ask "is anything free?" of a tool that claims, add a read-only verb that shares the same rules, and prove it by hashing the claims file (#3737)
Topics: workers testing

The split back-off wanted to know whether the p0 step picker had a free key. Calling `pick` would have taken a claim (and a count toward retirement) just by asking. A second copy of the free-key rules would drift. So `p0_step.py free` runs the same `pick` code with `write=False`: no lock, no claim, no count. The test records the claims file sha256 before and after, and checks no `.counts` or `.lock` file appears.
