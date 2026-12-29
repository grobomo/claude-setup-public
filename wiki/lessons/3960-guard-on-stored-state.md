# Lesson: make a post-once guard read the stored state, written before the post, not a memory flag (#3960)
Topics: comms-app testing

The case watch writes notes_chain.answer first and then posts. The next pass skips any note whose stored status is no longer "open", so a restart cannot post twice. A test that runs two passes over the same state proves the guard. A mutation that drops it gets caught.
