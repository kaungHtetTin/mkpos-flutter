// Run node tool/tablet-preview/server.cjs after flutter build web.
// Open http://127.0.0.1:8765/tablet. API requests use live shop data.
const http = require("node:http"),
  https = require("node:https"),
  fs = require("node:fs"),
  path = require("node:path");
const root = path.resolve(__dirname, "../../build/web"),
  origin = "http://127.0.0.1:8765";
const remote = "www.mkposmyanmar.com";
const types = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript",
  ".json": "application/json",
  ".wasm": "application/wasm",
  ".css": "text/css",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".ttf": "font/ttf",
  ".woff2": "font/woff2",
};
http
  .createServer((req, res) => {
    const fail = (code) => {
      res.writeHead(code);
      res.end();
    };
    if (
      req.headers.host !== "127.0.0.1:8765" ||
      (req.headers.origin && req.headers.origin !== origin)
    )
      return fail(403);
    res.setHeader("Cache-Control", "no-store");
    res.setHeader("X-Frame-Options", "SAMEORIGIN");
    let url, pathname;
    try {
      url = new URL(req.url, origin);
      pathname = decodeURIComponent(url.pathname);
    } catch {
      return fail(400);
    }
    if (
      url.origin !== origin ||
      pathname.includes("..") ||
      pathname.includes("\\")
    )
      return fail(400);
    const buyerRoute =
      /^\/public\/api\/shop-admin\/customers\/(?:account:[1-9]\d*|guest:[a-f0-9]{64})(?:\/(?:history|chat|credit-contact|block))?$/;
    if (
      pathname.includes(":") &&
      !(url.pathname.startsWith("/public/api/") && buyerRoute.test(pathname))
    )
      return fail(400);
    if (url.pathname.startsWith("/public/api/")) {
      if (
        req.headers["x-mkpos-auth"] !== "token" ||
        req.headers["x-mkpos-client"] !== "web" ||
        req.headers["sec-fetch-site"] !== "same-origin"
      )
        return fail(403);
      const headers = {};
      for (const k of [
        "content-type",
        "authorization",
        "accept",
        "x-mkpos-client",
        "x-mkpos-auth",
        "content-length",
      ])
        if (req.headers[k]) headers[k] = req.headers[k];
      const proxy = https.request(
        {
          hostname: remote,
          path: url.pathname + url.search,
          method: req.method,
          headers,
        },
        (up) => {
          for (const k of [
            "content-type",
            "content-disposition",
            "retry-after",
          ])
            if (up.headers[k]) res.setHeader(k, up.headers[k]);
          res.writeHead(up.statusCode);
          up.pipe(res);
        },
      );
      proxy.on("error", () => (res.headersSent ? res.destroy() : fail(502)));
      req.pipe(proxy);
      return;
    }
    if (!["GET", "HEAD"].includes(req.method)) return fail(405);
    if (pathname === "/tablet") {
      res.setHeader("Content-Type", types[".html"]);
      return res.end(fs.readFileSync(__dirname + "/tablet.html"));
    }
    if (pathname === "/") pathname = "/index.html";
    const file = path.join(root, pathname);
    if (!fs.statSync(file, { throwIfNoEntry: false })?.isFile())
      return fail(404);
    res.setHeader(
      "Content-Type",
      types[path.extname(file)] || "application/octet-stream",
    );
    if (pathname === "/index.html") {
      const script = `<script>
   const originalFetch=window.fetch.bind(window);
   window.fetch=(input,init)=>{
     const url=new URL(input instanceof Request?input.url:String(input),location.href);
     if(url.origin==='https://www.mkposmyanmar.com'&&url.pathname.startsWith('/public/api/')){
       const local=location.origin+url.pathname+url.search;
       input=input instanceof Request?new Request(local,input):local;
     }
     return originalFetch(input,init);
   };
   </script>`;
      return res.end(
        fs.readFileSync(file, "utf8").replace("<head>", "<head>" + script),
      );
    }
    fs.createReadStream(file).pipe(res);
  })
  .listen(8765, "127.0.0.1");
