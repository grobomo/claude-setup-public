# Lesson: test the form the writer really produces, not the form the fix expects (#4333)
Topics: daily-reflection

The #4101 tests hand-wrote wiki/PATH.md:N, a form the prompt never asked for, so they passed while the real run was refused. Feed the tests the prompt's own form, and make the code accept it.
