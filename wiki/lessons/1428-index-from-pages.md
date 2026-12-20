# Lesson: a generated file that is committed still conflicts; generate it on demand (#1428)
Topics: wiki-and-docs

Moving index lines into each page ends hand-edit conflicts, but committing the generated index would bring them back (every PR regenerates it). Build it on demand and gitignore it, as for wiki/topics/. To list a page, add `<!-- Index: TITLE || NOTE -->` near its top.
