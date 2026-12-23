<!-- Index: Lesson 2406: fallback bullets must be whole lines of 20+ chars -->
# Lesson: a fallback that quotes facts line by line only works if every fact line is 20+ chars and self-labelled (#2406)
Topics: testing

The claim gate proves only whole-line copies of 20+ chars without a model (#2101). The daily reflection facts-only fallback (#2120) made one bullet per facts.md line, so code fence markers and short lines like "Reopened: none" went to the model judge, which refused. Fix at the writer: one labelled line per fact, no fences; the fallback also drops fence lines. Test the fallback by running every bullet through whole_line_copy.
