# Lesson: to decide whether root may trust a path, lstat each part and refuse symlinks; realpath first checks the target, not the path a user can change (#2961)
Topics: security testing

realpath resolves a link in a user-writable folder to a root-owned file, so an owner check on the result passes although the user can repoint the link. Walk the unresolved absolute path with os.lstat instead and refuse any S_ISLNK part. Test without sudo: link to a real root-owned system file such as /usr/bin/env.
