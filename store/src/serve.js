// Static server for the screenshot pages, used by tools/screenshots.ps1:
//   node serve.js <dir> <port>
// Puchne's overlay needs a real http:// page to open on, so the sample
// article can't be loaded from file://.
const http = require("http");
const fs = require("fs");
const path = require("path");
const root = path.resolve(process.argv[2]);
const port = Number(process.argv[3] || 8765);
const types = { ".html": "text/html; charset=utf-8", ".png": "image/png", ".css": "text/css", ".js": "text/javascript", ".svg": "image/svg+xml" };
http.createServer((req, res) => {
  let p = decodeURIComponent(new URL(req.url, "http://x").pathname);
  if (!path.extname(p)) p += ".html";
  const file = path.join(root, p);
  if (!file.startsWith(root)) { res.writeHead(403); return res.end(); }
  fs.readFile(file, (err, buf) => {
    if (err) { res.writeHead(404); return res.end("not found"); }
    res.writeHead(200, { "content-type": types[path.extname(file)] || "application/octet-stream" });
    res.end(buf);
  });
}).listen(port, "127.0.0.1", () => console.log("serving", root, "on", port));
