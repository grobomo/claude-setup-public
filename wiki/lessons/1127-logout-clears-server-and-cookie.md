# Lesson: a logout must delete the server-side session, not only the cookie (#1127)

The login gate keeps only a SHA-256 of each session token. A logout that just cleared the browser cookie would leave the token valid for anyone who copied it. The logout route removes the hash from the session file and also sends a cookie with Max-Age=0. It sits behind the gate and the app token check, so a stranger cannot log the user out.

Check: after logout, the old cookie value must get 401 (test L22 in modules/comms-app/tests/test_comms_app_login.sh), not only a cleared cookie.
