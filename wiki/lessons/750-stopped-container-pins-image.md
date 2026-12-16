# Lesson: a stopped container still pins its image, so prune skips it (#750)

`podman stop` leaves the container in `podman ps -a`. Image prune only removes images no container uses, and a stopped container counts as a user. So old browser images piled up after every rebuild. Fix: `podman rm -f` right after the stop (`-f` so the kill switch still cleans up if the stop failed).

Check: `modules/browsing/tests/test_start_stop.sh` fails ("removes container after stop") if the rm line is dropped.
