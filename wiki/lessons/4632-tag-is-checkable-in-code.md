# Lesson: a "(evidence N)" tag is a checkable statement, so refuse in code when it is false (#4632)
Topics: testing

Do not hand a tagged quote that fails its own entry to a model: the model may reword it away. Also never pick evidence with `ls -t`: it races other writers; use the path.
