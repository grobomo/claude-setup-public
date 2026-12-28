# Lesson: ansible-inventory --list shows only set vars, so a check for "left to the role default" must read the role's defaults file (#3799)
Topics: deploy-and-services testing

`ansible-inventory --list` lists only variables the inventory sets; a role default never appears. To refuse a host that relies on the default deploy key, check that `vps_deploy_pubkey` is absent and read the default path from `roles/vps_deploy_user/defaults/main.yml`, so the check follows a changed default (#3799, #1199).
