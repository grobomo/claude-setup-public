# fonts: CI's font for the local browser check (#1033)

Liberation Sans 2.1.5 (Regular, Bold, Italic, BoldItalic), copied
from the AlmaLinux 10 packages `liberation-sans-fonts-2.1.5-11.el10`
and `liberation-fonts-common` (licence), both `rpm -K` signature OK.
Licence: SIL Open Font License 1.1, see LICENSE-LiberationSans.txt.
Hashes: SHA256SUMS (checked by ../test_local_ci_font.py).

Why: CI's Chrome draws the comms app in Liberation Sans; the local
browser image has Noto Sans, so text wraps differently and layout
checks disagree. `../run-in-browser-image.sh` (local only) makes
fontconfig prefer these files. CI does not use them.

Update: download the newer RPM, `rpm -K` it, copy the .ttf files,
run `sha256sum *.ttf > SHA256SUMS`, then the test (check 3a must
still give CI's probe width).
