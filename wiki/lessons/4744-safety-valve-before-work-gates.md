# Lesson: in a chain of early-return gates, put the safety valve first (#4744)
Topics: testing general

A stop hook returned at the first gate that had work (waiting items), so the restart ask behind it never ran and the context refilled after every compaction. Order matters: a gate that protects the session itself goes before gates that hand out work. Test the combination (items plus 2 compactions), not each gate alone.
