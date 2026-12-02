# WireGuard server preparation (Ubuntu VPS)

এই গাইড সার্ভার অ্যাডমিনের জন্য। শুধুমাত্র নিজের নিয়ন্ত্রিত সার্ভারে চালান। এটি server install/forwarding/firewall-এর ভিত্তি; production hardening, peer provisioning, monitoring এবং abuse prevention এখনও দরকার।

1. Ubuntu 22.04/24.04 VM তৈরি করুন।
2. Cloud firewall/security list-এ UDP 51820 inbound allow করুন।
3. VM-এ SSH করে চালান:

```bash
sudo apt update
sudo apt install -y wireguard iptables
umask 077
wg genkey | tee server_private.key | wg pubkey > server_public.key
```

4. `sudo nano /etc/sysctl.d/99-wireguard.conf`:
```ini
net.ipv4.ip_forward=1
net.ipv6.conf.all.forwarding=1
```
তারপর:
```bash
sudo sysctl --system
```

5. Server private key, public key, public IPv4, network interface এবং NAT rules অনুযায়ী `/etc/wireguard/wg0.conf` তৈরি করতে হবে। NAT interface/iptables rules না জেনে অন্ধভাবে কপি করা নিরাপদ নয়; এগুলো VM-এর network interface ও firewall অনুযায়ী নির্ধারণ করতে হবে।
6. প্রত্যেক ক্লায়েন্টের unique tunnel IP ও public key `[Peer]` হিসেবে server config-এ যোগ করুন।
7. `sudo systemctl enable --now wg-quick@wg0` চালিয়ে `sudo wg show` দিয়ে handshake যাচাই করুন।

Never share server private key or client private key. এই অ্যাপের device private key ডিভাইসেই থাকে; server-এ শুধু client public key যোগ করতে হয়।
