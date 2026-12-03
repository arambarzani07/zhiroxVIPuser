# Retired compatibility proxy

The Cloudflare Pages routes `/xx/api/v1/*` and `/xy/api/v1/*` intentionally fail closed. They return HTTP 503 and never forward credentials, request bodies, writes, or redirects. They do not affect the Owner app's direct FINAL configuration or the static Vercel customer portal.

Do not point these routes at the currently deployed `daftar-credit-gateway` merely to restore responses. That gateway still relays some traffic to a separate Daftar platform. Reopening either route requires a separately verified FINAL-only API contract and cross-tenant tests, or explicit authorization for a separately scoped integration. This code does not delete any data or change hosted gateway, database, cron, secret, or deployment settings.

Verify locally with `node --test scripts/test-retired-compat-proxy.mjs`.
