# Horizon Web CORS proxy

Needed only for `libraries.minecraft.net` (client libraries) and `resources.download.minecraft.net`
(sounds, other languages): Mojang serves them without CORS headers.

Deploy (free Cloudflare account):
1. Cloudflare dashboard → Workers & Pages → Create → Worker → Deploy, then Edit code.
2. Paste `worker.js`, Deploy.
3. Open the Horizon Web page, paste the `https://….workers.dev` URL into "CORS proxy", Save.

CLI alternative: `npx wrangler deploy web/proxy/worker.js --name horizon-cors --compatibility-date 2025-01-01`
