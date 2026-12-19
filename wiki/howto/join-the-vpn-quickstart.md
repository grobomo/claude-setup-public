# QuickStart: join the VPN from your phone
<!-- Index: QuickStart: join the VPN from your phone || for invited users, placeholders (#169) -->

For people your admin invited (#169). About 10 minutes. You need a phone (iPhone or Android) and a way to message your admin.

Words in CAPITALS like `SERVER_ADDRESS` are placeholders. Your admin sends you the real values (they keep them on a private reference page, see the end). Never post your values in public.

## 1. Install the app
Install "WireGuard" by WireGuard Development Team: links at https://www.wireguard.com/install/ (App Store, Google Play). Other apps with similar names are not the official one.

## 2. Make your key
1. Open WireGuard, tap `+`, then "Create from scratch".
2. Name the tunnel `ORG_TUNNEL_NAME`.
3. Tap the key icon (Generate keypair). Two keys appear.
4. Copy the PUBLIC key and send it to your admin.

Keep the private key on the phone. Never send it to anyone: whoever has it can act as you. Your admin never asks for it.

## 3. Wait for your address
Your admin adds your public key and replies with `YOUR_VPN_ADDRESS` (for example `10.0.0.7`). Each person gets their own.

## 4. Fill in the tunnel
Interface section:

```
Addresses:  YOUR_VPN_ADDRESS/32
DNS:        VPN_DNS
```

Tap "Add peer":

```
Public key:  SERVER_PUBLIC_KEY
Endpoint:    SERVER_ADDRESS:PORT
Allowed IPs: VPN_DNS/32
```

Leave the other fields empty. Save.

## 5. Connect and check
1. Switch the tunnel on.
2. Open `APP_URL` in your browser.
3. It loads: done. In the app, "Latest handshake" shows a recent time.

## If it does not work
- No handshake: check Endpoint and the server's public key, letter by letter. Copy-paste is safest.
- Handshake but page does not load: check Addresses and DNS.
- Still stuck: tell your admin the time you tried. Do not send screenshots that show your private key.
- Lost or new phone: make a new key (step 2) and send the new public key; the admin removes the old one.

## For admins: the values page
Keep one private page per organization with the real values (template: private wiki `vpn-values-TEMPLATE.md`). Copy it, fill it, then send each person their values plus a link to this page.

- `SERVER_ADDRESS`: server public IP or name
- `PORT`: WireGuard UDP port
- `SERVER_PUBLIC_KEY`: server public key
- `VPN_DNS`: server's VPN address
- `APP_URL`: address of the app
- `ORG_TUNNEL_NAME`: tunnel name to use
- `YOUR_VPN_ADDRESS`: one per person

Adding a person: `modules/network/wireguard/manage-wireguard-peers.sh add NAME PUBLIC_KEY` (root, via a sudo plan). It picks the next free address and prints it.

Sources: [WireGuard install page](https://www.wireguard.com/install/); field meanings: [Ubuntu WireGuard guide](https://discourse.ubuntu.com/t/common-tasks-in-wireguard-vpn/30241); app screens: [Android walkthrough](https://dev.to/serhatteker/how-to-set-up-wireguard-vpn-client-on-android-phone-596e), [iPhone Endpoint format](https://help.mikrotik.com/docs/x/xwAZC).
