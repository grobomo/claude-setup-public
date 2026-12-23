# vps_deploy_user

The account the builder (Ansible) uses after root login is closed
(decided on #68, option a): key only, the key accepted only from the
builder's address (`from=` in authorized_keys, `man sshd` AUTHORIZED_KEYS
FILE FORMAT), sudo without password.

Risk, accepted: whoever controls the builder's key and address is root
here. The key never leaves the builder.

Set `vps_deploy_from` (builder's IP) in the private inventory. Then:

    A=ansible-playbook
    $A site.yml --tags deploy_user

Check from the builder: `ssh -i KEY deploy@SERVER sudo -n true`.

Fleet key from CI (#68 step c): `vps_deploy_pubkey` takes the key
as a string (wins over the file; the file is then never read).
`vps_deploy_key_any_source: true` drops `from=`: CI runners have no
fixed address. Set it only for a key that lives in a CI secret
behind a required reviewer. Risk, accepted on #68: the key then works
from anywhere; it never exists on a server.
Test: `tests/test_vps_deploy_user.sh` (root, container).
