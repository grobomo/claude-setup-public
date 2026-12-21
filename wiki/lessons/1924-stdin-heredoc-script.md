# Lesson: a script fed by a heredoc on stdin cannot also read stdin data (#1924)
Topics: shell-and-scripts
<!-- Index: Lesson: heredoc script and stdin data (#1924) -->

`python3 - <<'PY'` uses stdin for the program, so `json.load(sys.stdin)` sees EOF. Put the program in `-c "$py"` (from `py=$(cat <<'PY' ... PY)`) and stdin stays free. Check: pipe JSON in and see the output.
