# Lesson: a sanitiser that strips links needs a keep set built from a trusted source, matched on the whole link (#2866)
Topics: workers security

clean() removed every link, so split cards lost the links the Plan itself held. The fix is an optional keep set (links of the newest Plan comment only), compared as whole links with trailing ')].,' trimmed on both sides, so a look-alike with a longer tail is still removed. Default empty keeps other callers unchanged.
