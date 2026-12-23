# Lesson: "whole line" must compare with lines, not a substring of the text (#2111)
Topics: testing

A check that says "whole line" but tests `x in text` accepts any sub-span. Split the reference into lines and compare for equality, and test with a line wrapped across two evidence lines.
