# Lesson: in a bash script that wraps Python in single quotes, an apostrophe in a Python comment ends the quote and breaks the whole script (#1655)
Topics: shell-and-scripts testing

tools/route-prs is a bash file whose body is `python3 -c '...'`. A new comment "the router's wait()" closed the single quote; bash then failed with "syntax error near unexpected token" at that line, and every caller got empty output. Write such comments without apostrophes ("the router wait()").

Check: after editing a bash-wrapped Python tool, run its test once before anything else; a bash syntax error on a comment line means a stray quote.
