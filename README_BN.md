# ARiYAN VPN — Android-first full client starter

এই প্রজেক্টে premium dark/emerald UI এবং বাস্তব WireGuard client integration-এর ভিত্তি আছে। Android-এ `flutter_wireguard_tunnel` ব্যবহার করে `.conf` profile দিয়ে tunnel start/stop করা হয়।

## এখনই যা কাজ করে
- Home, Server Selection, Connecting/Connected state flow, Stats ও Settings UI
- ছয়টি country profile slot
- WireGuard `.conf` profile paste/save
- Android VPN permission prompt
- আসল WireGuard tunnel start/stop (শুধু সঠিক সার্ভার কনফিগারেশন ও server peer registration থাকলে)
- Tunnel state যাচাই; কানেকশন ব্যর্থ হলে error দেখায়
- Fake ping, fake IP, fake speed বা fake uptime দেখায় না

## এখনো কী লাগবে
- প্রতিটি দেশের বাস্তব WireGuard server এবং public endpoint
- প্রত্যেক ফোনের public key-কে server peer হিসেবে যোগ করা
- বাস্তব traffic telemetry / speed measurement integration
- iOS-এর Packet Tunnel extension, Apple signing এবং Mac/Xcode build
- Kill switch: Android Settings → Network & Internet → VPN → ARiYAN VPN → Always-on VPN / Block connections without VPN (যদি ডিভাইসে অপশন থাকে)
- Privacy policy, support and security review before public release

## Android ফোন থেকে APK বানানো (GitHub Actions)
1. GitHub-এ `ariyan-vpn` নামে repository বানান।
2. প্রথমে Add file → Create new file থেকে `.github/workflows/build.yml` নামে ফাইল তৈরি করে এই ZIP-এর `.github/workflows/build.yml`-এর সম্পূর্ণ কোড বসিয়ে Commit করুন।
3. এরপর Add file → Upload files থেকে `ARIYAN_VPN_Android_WireGuard_Starter.zip` ফাইলটি repository root-এ upload করে Commit করুন।
4. GitHub Actions ZIP extract করে Flutter project build করবে। GitHub → Actions → Build ARiYAN VPN Android APK খুলুন।
5. সফল হলে Artifacts থেকে `ariyan-vpn-android-apk` ডাউনলোড করে extract করুন।
6. `app-release.apk` ইনস্টল করুন।

## Server config কীভাবে দিতে হবে
প্রতিটি সার্ভারের জন্য WireGuard client config তৈরি করতে হবে। এই অ্যাপ ডিভাইসে নিজস্ব key pair তৈরি করে। তাই config-এ `[Interface]` অংশের `PrivateKey = ...` লাইন বাদ দিন। সার্ভারে সেই ডিভাইসের public key peer হিসেবে যোগ করতে হবে। তারপর `[Interface]`-এ Address, `[Peer]`-এ server `PublicKey`, `Endpoint`, `AllowedIPs` এবং প্রয়োজনমতো `DNS` রাখুন।

নমুনা কাঠামো (বাস্তব key/IP নয়):
```ini
[Interface]
Address = 10.8.0.2/32
DNS = 1.1.1.1

[Peer]
PublicKey = SERVER_PUBLIC_KEY_BASE64
Endpoint = YOUR_SERVER_PUBLIC_IP:51820
AllowedIPs = 0.0.0.0/0, ::/0
PersistentKeepalive = 25
```

গুরুত্বপূর্ণ: এই নমুনা সরাসরি কাজ করবে না। `SERVER_PUBLIC_KEY_BASE64`, endpoint, tunnel address এবং server-side peer config বাস্তব সার্ভার অনুযায়ী বসাতে হবে। server-এর peer-এ এই ফোনের `publicKey()` নিবন্ধিত থাকতে হবে। Settings → Device Public Key থেকে ফোনের public key কপি করে সার্ভার অ্যাডমিনকে দিন; সার্ভারের `[Peer]` অংশে এটি যোগ করতে হবে। স্বয়ংক্রিয় server registration API এখনো নেই, তাই peer registration ম্যানুয়ালি করতে হবে।

## iOS সীমাবদ্ধতা
এই ZIP-এ iOS project folder GitHub Actions-এ তৈরি হবে, কিন্তু বাস্তব iOS VPN চালু করতে `flutter_wireguard_tunnel`-এর Packet Tunnel extension Xcode-এ configure করতে হয়। এর জন্য Mac/Xcode, Apple Developer Program paid membership ও signing প্রয়োজন। Android-only ফোন থেকে সম্পূর্ণ iOS VPN release করা যাবে না।

## Free hosting
Oracle Always Free-তে compute/bandwidth সীমা, home-region capacity, idle-instance reclaim policy ও terms আছে। Free tier-এ ছয়টি দেশের আলাদা সার্ভার বা unlimited VPN traffic নিশ্চিত নয়। Free tier-এর বাইরে resource তৈরি করবেন না; billing alert/compartment quota ব্যবহার করুন।
