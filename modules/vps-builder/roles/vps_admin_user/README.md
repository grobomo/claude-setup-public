# vps_admin_user

The person's own admin account (#68): member of the admin group
(default `wheel`), password locked at creation, ssh keys from a
file on the control machine. Refuses root, the deploy name, Claude's own account name
(`vps_claude_user`, default `claude`), a bad
name or a key file without a public key.

Set `vps_admin_user` and `vps_admin_keys_file` in the private
inventory. A password the person sets later is kept on a rerun
(`update_password: on_create`).

Test: `tests/test_vps_admin_user.sh` (root, container).
Local run: `podman run --rm -v $PWD/modules/vps-builder:/vb:ro,z IMAGE sh /vb/tests/test_vps_admin_user.sh` with an image that has ansible-core.
