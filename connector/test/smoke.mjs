// Smoke test with mocked upstream APIs: node test/smoke.mjs
import assert from "node:assert/strict";
import worker from "../src/index.js";

const SECRET = "test-secret-0123456789abcdef";
const env = { MCP_SECRET: SECRET };
const now = Math.floor(Date.now() / 1000);
const days = (n) => new Date(Date.now() - n * 864e5).toISOString();

const routes = {
  "api.rolimons.com/items/v2/itemdetails": () => ({ success: true, items: {
    "1365767": ["Valkyrie Helm", "VH", 300000, 320000, 320000, 3, 2, -1, -1, -1],
    "21070012": ["Dominus Empyreus", "DE", 9000000, 15000000, 15000000, 4, 3, -1, -1, 1],
    "1029025": ["The Classic ROBLOX Fedora", "CRF", 50000, -1, 50000, 1, 0, 1, -1, -1],
  }}),
  "api.rolimons.com/tradeads/v1/getrecentads": () => ({ success: true, trade_ads: [
    [1, now - 120, 5, "trader1", { items: [1365767] }, { items: [], tags: ["any", "upgrade"] }],
    [2, now - 60, 6, "trader2", { items: [1029025] }, { items: [21070012], robux: 0 }],
  ]}),
  "www.rolimons.com/item/": () => new Response(`<script>var item_details_data = {"best_price":310000,"num_copies":"1,234"};
    var history_data = {"num_points":3,"timestamp":[${now - 100 * 86400},${now - 20 * 86400},${now}],"rap":[280000,290000,300000],"value":[300000,300000,320000]};</script>`),
  "users.roblox.com/v1/usernames/users": (init) => {
    const name = JSON.parse(init.body).usernames[0];
    return { data: name === "nobody" ? [] : [{ id: name === "priv" ? 2 : 1, name, displayName: name }] };
  },
  "inventory.roblox.com/v1/users/2/": () => new Response("{}", { status: 403 }),
  "inventory.roblox.com/v1/users/1/": (init, url) => url.includes("cursor=") ?
    { data: [{ assetId: 1029025, name: "Fedora", serialNumber: null, recentAveragePrice: 50000 }], nextPageCursor: null } :
    { data: [{ assetId: 1365767, name: "VH", recentAveragePrice: 1 }, { assetId: 1365767, name: "VH" }, { assetId: 999, name: "Unknown Hat", recentAveragePrice: 77 }], nextPageCursor: "abc" },
  "economy.roblox.com/v1/assets/": () => ({ assetStock: null, sales: 5000, numberRemaining: null, recentAveragePrice: 300000, originalPrice: 1000,
    priceDataPoints: [{ value: 300000, date: days(0) }, { value: 290000, date: days(25) }, { value: 250000, date: days(80) }],
    volumeDataPoints: [{ value: 3, date: days(1) }, { value: 4, date: days(40) }] }),
};
let calls = 0;
globalThis.fetch = async (url, init = {}) => {
  calls++;
  const key = Object.keys(routes).find((k) => url.includes(k));
  if (!key) throw new Error("unmocked " + url);
  const r = routes[key](init, url);
  return r instanceof Response ? r : new Response(JSON.stringify(r), { headers: { "content-type": "application/json" } });
};

const post = (body, path = `/mcp/${SECRET}`) => worker.fetch(new Request("https://x.workers.dev" + path, { method: "POST", body: JSON.stringify(body), headers: { "content-type": "application/json" } }), env, { waitUntil() {} });
let id = 0;
const call = async (name, args) => {
  const r = await (await post({ jsonrpc: "2.0", id: ++id, method: "tools/call", params: { name, arguments: args } })).json();
  const res = r.result;
  return { err: res.isError, text: res.content[0].text, data: res.isError ? null : JSON.parse(res.content[0].text) };
};

// routing / auth
assert.equal((await post({}, "/mcp")).status, 404);
assert.equal((await post({}, "/mcp/wrong-secret-xxxxxxxxxxxx")).status, 404);
assert.equal((await worker.fetch(new Request(`https://x/mcp/${SECRET}`), env, {})).status, 405);
assert.equal((await worker.fetch(new Request(`https://x/mcp/${SECRET}`, { method: "POST", body: "{}" }), {}, {})).status, 503);

// protocol
const init = await (await post({ jsonrpc: "2.0", id: 0, method: "initialize", params: { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "t", version: "1" } } })).json();
assert.equal(init.result.protocolVersion, "2025-06-18");
assert.equal((await post({ jsonrpc: "2.0", method: "notifications/initialized" })).status, 202);
const list = await (await post({ jsonrpc: "2.0", id: 1, method: "tools/list" })).json();
assert.deepEqual(list.result.tools.map((t) => t.name), ["search_items", "get_item", "evaluate_trade", "get_inventory", "get_item_trade_ads", "get_value_history"]);

// tools
let r = await call("search_items", { query: "vh" });
assert.equal(r.data.results[0].name, "Valkyrie Helm");
r = await call("search_items", { query: "dominus" });
assert.equal(r.data.results[0].id, 21070012);
r = await call("get_item", { item: "DE" });
assert.equal(r.data.value, 15000000); assert.equal(r.data.page_details.best_price, 310000); assert.ok(r.data.value_change);
r = await call("evaluate_trade", { give: ["VH", "VH"], get: ["Classic ROBLOX Fedora", "nope"] });
assert.equal(r.data.give.total_value, 640000); assert.equal(r.data.get.total_value, 50000);
assert.ok(r.data.warnings[0].includes("projected") && r.data.warnings[0].includes("falling trend"));
assert.equal(r.data.unresolved.length, 1);
r = await call("get_inventory", { username: "someone" });
assert.equal(r.data.total_limiteds, 4); assert.equal(r.data.total_value, 320000 * 2 + 50000 + 77); assert.equal(r.data.items[0].count, 2);
r = await call("get_inventory", { username: "priv" });
assert.equal(r.data.private, true);
r = await call("get_inventory", { username: "nobody" });
assert.ok(r.err && r.text.includes("not found"));
r = await call("get_item_trade_ads", { item: 21070012 });
assert.equal(r.data.count, 1); assert.equal(r.data.ads[0].request.items[0], "Dominus Empyreus");
assert.equal(r.data.ads[0].request.value, 15000000); assert.ok(r.data.note_history);

// ad history store: a fake SQLite DO (in-memory), ads persist after leaving the live window
{
  const { AdStore } = await import("../src/index.js");
  const rows = new Map();
  const sql = { exec(q, ...a) {
    if (q.startsWith("CREATE")) return { toArray: () => [] };
    if (q.startsWith("INSERT")) { const had = rows.has(a[0]); if (!had) rows.set(a[0], { ad_id: a[0], ts: a[1], user_id: a[2], username: a[3], offer: a[4], request: a[5], items: a[6] }); return { rowsWritten: had ? 0 : 1 }; }
    if (q.startsWith("DELETE")) { for (const [k, v] of rows) if (v.ts < a[0]) rows.delete(k); return {}; }
    if (q.includes("MIN(ts)")) return { toArray: () => [{ t: Math.min(...[...rows.values()].map((r) => r.ts)) }] };
    const needle = a[1].slice(1, -1);
    return { toArray: () => [...rows.values()].filter((r) => r.ts >= a[0] && r.items.includes(needle)).sort((x, y) => y.ts - x.ts) };
  } };
  const store = new AdStore({ storage: { sql } });
  const ADS = { idFromName: () => "g", get: () => ({ fetch: (u, init) => store.fetch(new Request(u, init)) }) };
  const env2 = { MCP_SECRET: SECRET, ADS };
  // older ads already stored (2 from same user, 1 too old)
  store.ingest([
    [10, now - 3600, 7, "old1", { items: [1365767] }, { items: [21070012] }],
    [11, now - 7200, 7, "old1", { items: [1365767] }, { items: [21070012] }],
    [12, now - 3 * 86400, 8, "ancient", { items: [1365767] }, { items: [21070012] }],
  ]);
  const call2 = async (args) => {
    const res = await worker.fetch(new Request(`https://x/mcp/${SECRET}`, { method: "POST", body: JSON.stringify({ jsonrpc: "2.0", id: 99, method: "tools/call", params: { name: "get_item_trade_ads", arguments: args } }) }), env2, { waitUntil() {} });
    return JSON.parse((await res.json()).result.content[0].text);
  };
  let d = await call2({ item: "DE" });
  assert.deepEqual(d.ads.map((x) => x.user), ["trader2", "old1"]); // newest first, one per user, 72h-old excluded
  assert.equal(d.matching_ads, 3); assert.ok(rows.has(2)); // live ad was saved to the store
  d = await call2({ item: "DE", one_per_user: false, side: "requesting" });
  assert.equal(d.ads.length, 3);
  d = await call2({ item: "VH", side: "offering", hours: 48 });
  assert.equal(d.ads.length, 2); assert.equal(d.ads[0].offer.value, 320000);
  await worker.scheduled({}, env2, {}); // cron path runs
}
r = await call("get_value_history", { item: "1365767" });
assert.equal(r.data.roblox.change_30d.from, 290000); assert.equal(r.data.rolimons.points, 3);
r = await call("get_item", { item: "zzz" });
assert.ok(r.err);

// errors don't crash; 429 retried at most twice
routes["economy.roblox.com/v1/assets/"] = () => new Response("", { status: 429, headers: { "retry-after": "0" } });
const before = calls;
r = await call("get_value_history", { item: "DE" });
assert.ok(r.data.roblox_error.includes("rate-limiting"));
assert.equal(calls - before, 3); // 1 try + 2 retries (item page cached)
console.log("all smoke tests passed");
