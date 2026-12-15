# Lesson: scope spacing cuts to one view and keep the 44 px tap height (#543)

Condensing the Now view meant less padding on rows. Global `li` rules would also shrink the lists elsewhere, so every rule is scoped to `#nowl`. Rows keep `min-height:44px` (the phone tap target, see ux-principles.md), so only the padding and gaps shrink, never the touch area. The worker header and the step line are both `.cr` rows inside `.cb`, so one `#nowl .cb .cr{line-height:1.2}` rule tightens both.

Check: `grep -c '#nowl li{padding' ` on app.css is 1, and test NC1 in test_serve_comms_app.sh asserts the exact rule text.
