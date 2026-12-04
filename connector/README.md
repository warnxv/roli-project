# Rolimons connector (remote MCP server)

Cloudflare Worker exposing Rolimons/Roblox data to Claude over Streamable HTTP.

- Endpoint: `https://rolimons-mcp.<your-subdomain>.workers.dev/mcp/<MCP_SECRET>` (POST only; all other paths 404)
- Tools: `search_items`, `get_item`, `evaluate_trade`, `get_inventory`, `get_item_trade_ads`, `get_value_history`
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
