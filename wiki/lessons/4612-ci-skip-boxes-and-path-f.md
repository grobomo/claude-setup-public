# Lesson: a doc test that skips phone-only boxes must still feed the rest a realistic path (#4612)
Topics: testing wiki-and-docs

A page box marked `<!-- ci-skip -->` is not run, so the other boxes are the only proof. Run them with F set to a path in a subfolder, not a bare name: the bare name hid that step 3 built a folder name containing a slash. Use the base name of F for derived names.
