// Horizon Web CORS proxy (Cloudflare Worker).
// Mojang's library and asset-object servers send no CORS headers, so browsers can't fetch them.
// This forwards GET/HEAD to an allowlist of Mojang hosts and adds CORS headers. It stores nothing.
// The page verifies every file's SHA-1 against research-lock.json / Mojang's manifests, so a
// tampering proxy would be caught.
//
// Usage: https://<your-worker>.workers.dev/?url=<encoded https URL>

const ALLOWED = new Set([
  "libraries.minecraft.net",
  "resources.download.minecraft.net",
]);

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, HEAD, OPTIONS",
  "Access-Control-Allow-Headers": "Range, Content-Type",
  "Access-Control-Expose-Headers": "Content-Length, Content-Range, Accept-Ranges, Content-Type",
  "Access-Control-Max-Age": "86400",
};

export default {
  async fetch(request) {
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
    if (request.method !== "GET" && request.method !== "HEAD") {
      return new Response("method not allowed", { status: 405, headers: CORS });
    }
    const raw = new URL(request.url).searchParams.get("url");
    let target;
    try { target = new URL(raw); } catch { return new Response("bad url", { status: 400, headers: CORS }); }
    if (target.protocol !== "https:" || !ALLOWED.has(target.hostname)) {
      return new Response("host not allowed", { status: 403, headers: CORS });
    }
    const headers = new Headers();
    const range = request.headers.get("Range");
    if (range) headers.set("Range", range);
    const upstream = await fetch(target.toString(), {
      method: request.method,
      headers,
      cf: { cacheEverything: true, cacheTtl: 86400 },
    });
    const out = new Headers(upstream.headers);
    for (const [k, v] of Object.entries(CORS)) out.set(k, v);
    return new Response(upstream.body, { status: upstream.status, headers: out });
  },
};
