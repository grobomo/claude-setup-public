# Lesson: a shell test that writes a file with a heredoc and holds a heredoc inside needs two different delimiters (#984)

I wrote a test script with `cat > f <<'EOF'` whose body also used `<<'EOF'` for python. The first inner `EOF` ended the outer heredoc, so the file lost its end and bash printed "EOF: command not found". Use a different word for the outer one (e.g. `TESTFILE`).

Check: after writing a file this way, run it once and look for "here-document ... delimited by end-of-file" warnings.
