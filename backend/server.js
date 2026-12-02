'use strict';
// ARiYAN VPN anonymous WireGuard device provisioning API.
// Run only on a server you control. The API stores public keys only.
const http = require('http');
const fs = require('fs');
const path = require('path');
const { execFile } = require('child_process');

const PORT = Number(process.env.API_PORT || 8787);
const STATE_FILE = process.env.PEERS_DB || path.join(__dirname, 'peers.json');
const MAX_PEERS_PER_SERVER = Number(process.env.MAX_PEERS_PER_SERVER || 250);
const RATE_WINDOW_MS = 60_000;
const RATE_MAX = Number(process.env.RATE_MAX_PER_MINUTE || 12);
const hits = new Map();

let servers;
try { servers = JSON.parse(process.env.ARIYAN_SERVERS_JSON || '[]'); }
catch (_) { throw new Error('ARIYAN_SERVERS_JSON must be valid JSON'); }
if (!Array.isArray(servers) || servers.length === 0) {
  throw new Error('Configure at least one server in ARIYAN_SERVERS_JSON');
}
for (const s of servers) {
  for (const k of ['id', 'name', 'flag', 'endpoint', 'publicKey', 'interface', 'configPath', 'subnet']) {
    if (!s[k]) throw new Error(`Server entry is missing ${k}`);
  }
  if (!/^[-a-z0-9_]+$/i.test(s.interface)) throw new Error('Invalid WireGuard interface name');
  if (!/^\d+\.\d+\.\d+\.0\/24$/.test(s.subnet)) throw new Error(`Only /24 IPv4 subnets are supported: ${s.subnet}`);
}

function readState() {
  try { return JSON.parse(fs.readFileSync(STATE_FILE, 'utf8')); }
  catch (e) { if (e.code === 'ENOENT') return {}; throw e; }
}
function writeState(state) {
  fs.mkdirSync(path.dirname(STATE_FILE), { recursive: true });
  const tmp = `${STATE_FILE}.tmp`;
  fs.writeFileSync(tmp, JSON.stringify(state, null, 2), { mode: 0o600 });
  fs.renameSync(tmp, STATE_FILE);
}
function ipToInt(ip) { return ip.split('.').reduce((n, p) => ((n << 8) | Number(p)) >>> 0, 0); }
function intToIp(n) { return [n >>> 24, (n >>> 16) & 255, (n >>> 8) & 255, n & 255].join('.'); }
function clientIp(subnet, used) {
  const base = ipToInt(subnet.replace('/24', ''));
  for (let host = 2; host <= 254; host++) {
    const candidate = intToIp((base + host) >>> 0);
    if (!used.has(candidate)) return candidate;
  }
  throw new Error('This server has no free client IP addresses.');
}
function validKey(key) { return typeof key === 'string' && /^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$/.test(key); }
function json(res, code, body) {
  const data = JSON.stringify(body);
  res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8', 'Content-Length': Buffer.byteLength(data), 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' });
  res.end(data);
}
function runWg(args) {
  return new Promise((resolve, reject) => execFile('wg', args, { timeout: 8000 }, (err, stdout, stderr) => {
    if (err) return reject(new Error((stderr || err.message || 'wg command failed').trim()));
    resolve(stdout);
  }));
}
function safeAppendPeer(configPath, publicKey, ip) {
  const line = `\n# ARiYAN managed peer ${ip}\n[Peer]\nPublicKey = ${publicKey}\nAllowedIPs = ${ip}/32\n`;
  fs.appendFileSync(configPath, line, { mode: 0o600 });
}
async function register(body) {
  const { deviceId, publicKey, serverId } = body || {};
  if (typeof deviceId !== 'string' || !/^[a-f0-9-]{36}$/i.test(deviceId)) throw new Error('Invalid device identifier.');
  if (!validKey(publicKey)) throw new Error('Invalid WireGuard public key.');
  const server = servers.find(s => s.id === serverId);
  if (!server) throw new Error('This country server is not available yet.');

  const state = readState();
  state[server.id] ||= {};
  const peers = state[server.id];
  let peer = Object.values(peers).find(p => p.deviceId === deviceId && p.publicKey === publicKey);
  if (!peer) {
    if (Object.keys(peers).length >= MAX_PEERS_PER_SERVER) throw new Error('This server is full. Please choose another country.');
    const used = new Set(Object.values(peers).map(p => p.ip));
    const ip = clientIp(server.subnet, used);
    // WireGuard receives only the device public key. The private key never leaves Android.
    await runWg(['set', server.interface, 'peer', publicKey, 'allowed-ips', `${ip}/32`]);
    safeAppendPeer(server.configPath, publicKey, ip);
    peer = { deviceId, publicKey, ip, createdAt: new Date().toISOString() };
    peers[publicKey] = peer;
    writeState(state);
  }

  const dns = server.dns || '1.1.1.1';
  const allowed = server.clientAllowedIps || '0.0.0.0/0, ::/0';
  const config = `[Interface]\nAddress = ${peer.ip}/32\nDNS = ${dns}\n\n[Peer]\nPublicKey = ${server.publicKey}\nEndpoint = ${server.endpoint}\nAllowedIPs = ${allowed}\nPersistentKeepalive = 25\n`;
  return { config, server: { id: server.id, name: server.name, endpoint: server.endpoint } };
}

const server = http.createServer(async (req, res) => {
  if (req.method === 'GET' && req.url === '/health') return json(res, 200, { ok: true, service: 'ariyan-vpn-api' });
  if (req.method === 'GET' && req.url === '/v1/servers') {
    return json(res, 200, { servers: servers.map(s => ({ id: s.id, name: s.name, flag: s.flag, region: s.region || 'Other' })) });
  }
  if (req.method !== 'POST' || req.url !== '/v1/devices/register') return json(res, 404, { error: 'Not found.' });
  const ip = (req.headers['x-forwarded-for'] || req.socket.remoteAddress || 'unknown').toString().split(',')[0].trim();
  const now = Date.now();
  const recent = (hits.get(ip) || []).filter(t => now - t < RATE_WINDOW_MS);
  if (recent.length >= RATE_MAX) return json(res, 429, { error: 'Too many setup attempts. Please wait one minute.' });
  recent.push(now); hits.set(ip, recent);
  let raw = '';
  req.on('data', chunk => { raw += chunk; if (raw.length > 8192) req.destroy(); });
  req.on('end', async () => {
    try {
      const body = JSON.parse(raw || '{}');
      const result = await register(body);
      json(res, 200, result);
    } catch (e) {
      json(res, 400, { error: e.message || 'Device registration failed.' });
    }
  });
});
server.listen(PORT, '127.0.0.1', () => console.log(`ARiYAN VPN API listening on 127.0.0.1:${PORT}`));
