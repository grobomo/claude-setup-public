# Lesson: a test stub must reject what the real tool rejects, or it hides wrong arguments (#422)

`report-ask-answers --propose` called `board list Queued Doing Inbox`. "Doing" is not a board status, so the real `tools/board` exits 2 with no output, the duplicate check never matched, and every weekly run added the same card again. The tests passed anyway: the stub board printed the list for any arguments and always exited 0. Two fixes: the tool now stops when `board list` fails (a failed check must block the write, not allow it), and the stub now exits 2 on an unknown status, like the real one.

Check: break the call on purpose (put the old status list back) and see a test fail. Before this change no test failed.
