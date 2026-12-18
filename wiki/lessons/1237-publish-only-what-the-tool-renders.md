# Lesson: when a page is generated, make the check compare the published file to a fresh render (#1237)

A template plus profiles is only safe if the published page cannot drift from them. A hand edit of the generated page would still pass every grep test while the hash the customer accepts, and the lists the runner enforces, no longer match what they read. `tools/render-consent --check` re-renders and fails on any difference, so the fix is always "edit the template or profile", never the output.

Also: a mutation that turns off "missing key" did not fail the test, because `string.Template.substitute` raises KeyError anyway (exit non-zero). The explicit check only adds a readable message. A mutation that survives like this is worth a look: here it is an equivalent mutant, not a gap.

Check: after changing the template or a profile, `tools/render-consent --check` must pass; do not edit `assisted-setup-consent.md` by hand.
