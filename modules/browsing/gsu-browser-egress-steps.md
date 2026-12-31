# gsu steps: browser egress allow list (#4437)
<!-- Index: gsu steps: browser egress allow list || root commands, needs approval -->

Needs root, so it waits in Pending approval. Design and why: [decision 0312](../../wiki/decisions/0312-browser-url-allow-list-per-role.md). Nothing else depends on it. Replace WORKER_UID with the worker's numeric uid (`id -u USER`), PORT 3128 with a free loopback port per worker (3128, 3129, ...).

## 1. Install the proxy (signed distro package)
```
dnf install -y squid
```
Why: the filtering proxy. dnf checks the repo signature.

## 2. Write the config from the role list
```
install -d -m 0755 /etc/squid/allow
install -m 0644 modules/browsing/allow-lists/worker.txt /etc/squid/allow/worker.txt
cat > /etc/squid/squid-worker.conf <<'CONF'
http_port 127.0.0.1:3128
acl role_ok dstdomain 127.0.0.1
acl role_port port 8080
http_access allow role_ok role_port
http_access deny all
access_log /var/log/squid/worker-access.log
CONF
squid -k parse -f /etc/squid/squid-worker.conf
```
Why: only the origin in worker.txt is allowed (host 127.0.0.1, port 8080); everything else is denied and logged. `squid -k parse` checks the syntax before it runs.

## 3. Firewall rule per worker uid
```
cat > /etc/nftables/browser-egress.nft <<'NFT'
table inet browser_egress {
  chain out {
    type filter hook output priority 0; policy accept;
    meta skuid WORKER_UID oifname "lo" ip daddr 127.0.0.1 tcp dport { 3128, 8080 } accept
    meta skuid WORKER_UID log prefix "browser-egress-drop " drop
  }
}
NFT
nft -c -f /etc/nftables/browser-egress.nft
nft -f /etc/nftables/browser-egress.nft
echo 'include "/etc/nftables/browser-egress.nft"' >> /etc/sysconfig/nftables.conf
```
Why: the worker uid may reach only its proxy (and the app); every other packet it sends is dropped and logged. The `-c` run checks the file before it loads. Note: this drops all other egress of that uid, including non-browser tools, so apply it only to a uid used for the browser (or run the browser as its own uid).

## 4. Enable and start
```
systemctl enable --now squid nftables
```

## Checks
1. `nft list ruleset | grep browser_egress` shows the table.
2. Blocked site fails and is logged (as the worker uid): `sudo -u WORKER curl -sS -m 5 -x http://127.0.0.1:3128 https://example.com` fails (403 or refused), and `grep example.com /var/log/squid/worker-access.log` shows DENIED. A direct `curl -m 5 https://example.com` as that uid times out; `journalctl -k | grep browser-egress-drop` shows it.
3. App works: `sudo -u WORKER curl -sS -m 5 -x http://127.0.0.1:3128 http://127.0.0.1:8080/` returns the app page.

## Undo
```
nft delete table inet browser_egress
sed -i '\#browser-egress.nft#d' /etc/sysconfig/nftables.conf
systemctl disable --now squid
```
