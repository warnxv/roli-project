# Rolimons connector (remote MCP server)

Cloudflare Worker exposing Rolimons/Roblox data to Claude over Streamable HTTP.

- Endpoint: `https://rolimons-mcp.<your-subdomain>.workers.dev/mcp/<MCP_SECRET>` (POST only; all other paths 404)
- Tools: `search_items`, `get_item`, `evaluate_trade`, `get_inventory`, `get_item_trade_ads`, `get_value_history`
- Trade ad history: a cron runs every minute and saves Rolimons' recent-ads feed into a SQLite Durable Object (`AdStore`, kept 48 h), so `get_item_trade_ads` returns up to 100 ads per item (newest first, one per user by default, with each side's value) instead of only the last few minutes. Options: `side`, `hours`, `limit`, `one_per_user`.
- Caching: item list 2 min, recent ads 1 min, other lookups 5 min (in-memory + Workers Cache API; note the Cache API is a no-op on `workers.dev`, so the in-memory layer does the work there)
- Upstream politeness: 12 s timeout, max 2 retries on 429, no other retries

## Deploy
`.github/workflows/deploy-connector.yml` deploys on any push touching `connector/`. GitHub secrets:
`CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `MCP_SECRET` (≥16 chars, e.g. `openssl rand -hex 24`; pushed as a Worker secret, never in code).

## Local
```
npm ci && npm test          # mocked smoke test
echo 'MCP_SECRET=dev-secret-1234567890' > .dev.vars && npx wrangler dev
```
