# ARiYAN VPN One-Tap API (বাংলা)

এই API Login ছাড়া Android ডিভাইসের WireGuard public key গ্রহণ করে, সার্ভারে peer যোগ করে এবং অ্যাপকে client config ফেরত দেয়। ফোনের private key কখনো API-তে পাঠানো হয় না।

## গুরুত্বপূর্ণ সীমাবদ্ধতা

- এই API নিজে VPN server বা দেশের IP তৈরি করে না। আগে আপনার নিয়ন্ত্রণে Ubuntu VPS/VM-এ WireGuard চালু থাকতে হবে।
- প্রতিটি ভৌগোলিক দেশের জন্য সেই দেশে আলাদা বাস্তব WireGuard server লাগবে। এই starter API একই মেশিনে থাকা এক বা একাধিক local WireGuard interface পরিচালনা করতে পারে; অন্য দেশের দূরবর্তী VPS পরিচালনার agent এখনো অন্তর্ভুক্ত নয়।
- অ্যাপের তালিকায় ছয়টি দেশ দেখা গেলেও API-তে কনফিগার না করা দেশ Connect হবে না। প্রথমে একটি server (উদাহরণ: Singapore, `id` অবশ্যই `sg`) চালু করুন।
- Anonymous registration অপব্যবহারের ঝুঁকি রাখে। এই starter-এ IP rate limit ও server peer cap আছে; public launch-এর আগে আরও abuse prevention, monitoring, privacy policy এবং quota দরকার।

## ১. WireGuard server প্রস্তুত করুন

আগের `../WIREGUARD_SERVER_GUIDE.md` অনুসরণ করে Ubuntu server-এ WireGuard চালু করুন। উদাহরণ হিসেবে:

- Interface: `wg0`
- Server tunnel address: `10.88.0.1/24`
- UDP port: `51820`
- Server config: `/etc/wireguard/wg0.conf`
- Client pool: `10.88.0.0/24`

`wg0.conf`-এ server-এর `[Interface]` private key, `Address`, `ListenPort`, forwarding এবং NAT সঠিকভাবে থাকতে হবে। `Endpoint` হবে server-এর public IP/DNS ও UDP port। Server public key হলো `wg show wg0 public-key`-এর output। Server private key কখনো API বা অ্যাপে দেবেন না।

## ২. API কপি ও চালু করুন

Node.js 20+ ইনস্টল করুন। এই `server/api` ফোল্ডারটি VPS-এ `/opt/ariyan-vpn-api`-তে কপি করুন। API-কে WireGuard interface পরিবর্তন ও config file-এ peer সংরক্ষণের অনুমতি দরকার, তাই উদাহরণ systemd unit root হিসেবে চলে। এটি security-sensitive: VPS-এ শুধু আপনার নিয়ন্ত্রণের কোড রাখুন, SSH key সুরক্ষিত রাখুন, API সরাসরি public port-এ expose করবেন না।

`ariyan-vpn-api.service.example` কপি করে `/etc/systemd/system/ariyan-vpn-api.service` বানান। `ariyan-vpn-api.env.example` কপি করে `/etc/ariyan-vpn-api.env` বানান। ওই env ফাইলে `YOUR_SERVER_PUBLIC_IP` ও `YOUR_WIREGUARD_SERVER_PUBLIC_KEY` বদলান। JSON-এর `id` অবশ্যই অ্যাপের দেশের ID-র সঙ্গে মিলতে হবে: `bd`, `sg`, `in`, `jp`, `de`, `us`। একাধিক local interface থাকলে JSON array-তে আরও entry দিন; প্রতিটি entry-তে unique `id`, `interface`, `configPath`, `subnet`, `endpoint`, `publicKey` দিন।

তারপর:

```bash
sudo mkdir -p /var/lib/ariyan-vpn
sudo systemctl daemon-reload
sudo systemctl enable --now ariyan-vpn-api
sudo systemctl status ariyan-vpn-api
curl http://127.0.0.1:8787/health
```

API কেবল `127.0.0.1:8787`-এ listen করে। Public access দিতে Nginx/Caddy দিয়ে HTTPS reverse proxy করুন; TLS ছাড়া API URL ব্যবহার করবেন না। Reverse proxy-তে request body ছোট রাখুন, access log-এ registration body log করবেন না এবং rate limit দিন। Cloud firewall-এ শুধু প্রয়োজনীয় HTTPS এবং WireGuard UDP port খুলুন।

## ৩. GitHub-এ API URL Secret দিন

GitHub Repository → Settings → Secrets and variables → Actions → New repository secret:

- Name: `ARIYAN_API_BASE_URL`
- Value: `https://আপনার-API-ডোমেইন`

শেষে slash না দিলেও চলবে। Secret সেট করার পর Actions থেকে Build workflow চালান। Workflow APK-তে API URL compile করবে।

## ৪. API endpoints

- `GET /health` — health check
- `GET /v1/servers` — configured server metadata
- `POST /v1/devices/register` — JSON body: `deviceId`, `publicKey`, `serverId`, `platform`; success response-এ `config` ফেরত আসে

API server-এর `wg set` command দিয়ে peer যোগ করে এবং `wg0.conf`-এ peer block append করে persistence রাখে। `peers.json` backup নিন। API restart-এর পরও `wg0.conf`-এ peer থাকবে।

## ৫. প্রথম পরীক্ষা

1. প্রথমে শুধু একটি বাস্তব সার্ভার `sg` ID দিয়ে কনফিগার করুন।
2. API health check সফল করুন।
3. GitHub secret সেট করে নতুন APK build করুন।
4. ফোনে APK ইনস্টল করে Singapore নির্বাচন করুন, Connect চাপুন।
5. Android-এর VPN permission prompt এলে Allow দিন।
6. Server-এ `sudo wg show` চালিয়ে latest handshake দেখুন।
7. Client-এর public IP server-এর public IP হয়েছে কি না যাচাই করুন।

যদি Android API-তে registration সফল হয় কিন্তু handshake না হয়, UDP 51820, cloud firewall, server forwarding/NAT এবং server public endpoint পরীক্ষা করুন।
