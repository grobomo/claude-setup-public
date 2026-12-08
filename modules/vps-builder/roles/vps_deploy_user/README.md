# vps_deploy_user

The account the builder (Ansible) uses after root login is closed
(decided on #68, option a): key only, the key accepted only from the
builder's address (`from=` in authorized_keys, `man sshd` AUTHORIZED_KEYS
FILE FORMAT), sudo without password.

Risk, accepted: whoever controls the builder's key and address is root
here. The key never leaves the builder.

Set `vps_deploy_from` (builder's IP) in the private inventory. Then:

    ansible-playbook site.yml --tags deploy_user

Check from the builder: `ssh -i KEY deploy@SERVER sudo -n true`.
