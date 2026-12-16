# Lesson: check an upload's content as well as its name, and serve it as a download (#774)

An extension is a claim by the sender. For files the app stores and later serves, check the content on the server (PDF starts with `%PDF-`; text is UTF-8 with no NUL), keep a short list of types, make the stored name yourself, and answer every download with `Content-Disposition: attachment`, `nosniff` and a fixed type. Then a `.pdf` holding HTML can neither get in nor run in the app's origin. Test the refusals (wrong magic, NUL, .html/.svg/.zip, over the size) and then break the check on purpose: dropping the magic check made 7 tests fail.

Check: `tools/run-mutation modules/comms-app/serve-comms-app.py 'if not raw.startswith(b"%PDF-"):' 'if False:' -- bash modules/comms-app/tests/test_serve_comms_app.sh` says CAUGHT.
