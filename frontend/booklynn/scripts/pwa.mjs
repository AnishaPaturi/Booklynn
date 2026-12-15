import fs from "node:fs";
const file = "dist/index.html";
const html = fs
  .readFileSync(file, "utf8")
  .replace(
    "</head>",
    '<link rel="icon" href="/192.png"><link rel="manifest" href="/manifest.webmanifest"><meta name="theme-color" content="#6B2D25"><link rel="apple-touch-icon" href="/192.png"></head>',
  );
fs.writeFileSync(file, html);
const assets = fs
  .readdirSync("dist", { recursive: true })
  .filter((f) => fs.statSync("dist/" + f).isFile() && !f.endsWith("sw.js"))
  .map((f) => "/" + f.replaceAll("\\", "/"));
fs.writeFileSync(
  "dist/sw.js",
  `const version="booklynn-${Date.now()}",assets=${JSON.stringify(assets)}
self.addEventListener('install',e=>e.waitUntil(caches.open(version).then(c=>c.addAll(assets))))
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith('booklynn-')&&k!==version).map(k=>caches.delete(k))))))
self.addEventListener('fetch',e=>{
const u=new URL(e.request.url)
if(u.origin!==location.origin||e.request.method!=='GET')return
const path=u.pathname==='/'?'/index.html':decodeURIComponent(u.pathname)
if(assets.includes(path))e.respondWith(caches.open(version).then(async c=>await c.match(path)||fetch(e.request)))
})`,
);

