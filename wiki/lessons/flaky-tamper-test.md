# Lesson: a tamper test must prove the data changed

`test_sign_log_cert.sh` test 17 broke a CSR by setting its last byte to `\001`. The signature is random, so 1 run in 256 the byte already was `\001`: the "tampered" CSR was valid and the test failed on main (2026-12-14).

- Change data with XOR (`b ^ 1`), never by writing a fixed value.
- Assert the change: `cmp -s good bad && echo BUG`.
- A rare red on main with no related change is a hint of a random input, not a bad merge.
