// Rolimons MCP connector — a stateless remote MCP server (Streamable HTTP) for Cloudflare Workers.
// Endpoint: POST /mcp/<MCP_SECRET>. Everything else returns 404.

const SERVER_INFO = { name: "rolimons-connector", version: "1.0.0" };
const PROTOCOL_VERSIONS = ["2025-06-18", "2025-03-26", "2024-11-05"];
const UA = "rolimons-mcp-connector/1.0 (Cloudflare Worker)";

const ITEMS_TTL = 120; // seconds — Rolimons item list
const LOOKUP_TTL = 300; // seconds — everything else
const ADS_TTL = 60; // seconds — recent trade ads

const DEMAND = { "-1": "None", 0: "Terrible", 1: "Low", 2: "Normal", 3: "High", 4: "Amazing" };
const TREND = { "-1": "None", 0: "Lowering", 1: "Unstable", 2: "Stable", 3: "Raising", 4: "Fluctuating" };

class ToolError extends Error {}

// ---------------------------------------------------------------- HTTP entry

export default {
  async fetch(request, env, ctx) {
    try {
      return await handle(request, env, ctx);
    } catch (e) {
      return json({ jsonrpc: "2.0", id: null, error: { code: -32603, message: "Internal error: " + msg(e) } }, 500);
    }
  },
  // Cron (every minute): copy Rolimons' short "recent ads" window into the ad store so history builds up.
  async scheduled(event, env, ctx) {
    if (!env.ADS) return;
    const recent = await httpJson("https://api.rolimons.com/tradeads/v1/getrecentads");
    await adStore(env).fetch("https://ads/ingest", { method: "POST", body: JSON.stringify({ ads: recent.trade_ads || [] }) });
  },
};

// ---------------------------------------------------------------- trade ad store (SQLite Durable Object)

const ADS_KEEP_HOURS = 48;
const adStore = (env) => env.ADS.get(env.ADS.idFromName("global"));

export class AdStore {
  constructor(state) {
    this.sql = state.storage.sql;
    // One row per ad. `items` is ",id,id," over both sides so a LIKE finds an item without extra index writes.
    this.sql.exec(`CREATE TABLE IF NOT EXISTS ads (
      ad_id INTEGER PRIMARY KEY, ts INTEGER NOT NULL, user_id INTEGER, username TEXT,
      offer TEXT, request TEXT, items TEXT)`);
    this.lastPrune = 0;
  }

  async fetch(request) {
    const url = new URL(request.url);
    const body = request.method === "POST" ? await request.json() : {};
    if (url.pathname === "/ingest") return Response.json(this.ingest(body.ads || []));
    if (url.pathname === "/query") return Response.json(this.query(body));
    return new Response("Not found", { status: 404 });
  }

  ingest(ads) {
    let added = 0;
    for (const ad of ads) {
      if (!Array.isArray(ad)) continue;
      const [adId, ts, userId, username, offer = {}, request = {}] = ad;
      if (!adId || !ts) continue;
      const ids = [...(offer.items || []), ...(request.items || [])].map(String);
      const cur = this.sql.exec(
        "INSERT OR IGNORE INTO ads (ad_id, ts, user_id, username, offer, request, items) VALUES (?, ?, ?, ?, ?, ?, ?)",
        adId, ts, userId ?? null, username ?? null, JSON.stringify(offer), JSON.stringify(request), "," + ids.join(",") + ","
      );
      added += cur.rowsWritten ? 1 : 0;
    }
    const now = Date.now();
    if (now - this.lastPrune > 3600e3) {
      this.lastPrune = now;
      this.sql.exec("DELETE FROM ads WHERE ts < ?", Math.floor(now / 1000) - ADS_KEEP_HOURS * 3600);
    }
    return { added };
  }

  query({ item, since }) {
    const rows = this.sql
      .exec("SELECT * FROM ads WHERE ts >= ? AND items LIKE ? ORDER BY ts DESC LIMIT 2000", since, `%,${item},%`)
      .toArray();
    const oldest = this.sql.exec("SELECT MIN(ts) AS t FROM ads").toArray()[0]?.t ?? null;
    return {
      oldest,
      ads: rows.map((r) => [r.ad_id, r.ts, r.user_id, r.username, JSON.parse(r.offer), JSON.parse(r.request)]),
    };
  }
}

async function handle(request, env, ctx) {
  const url = new URL(request.url);
  const secret = env.MCP_SECRET;
  const m = url.pathname.match(/^\/mcp\/([^/]+)\/?$/);
  if (!m) return new Response("Not found", { status: 404 });
  if (!secret || secret.length < 16) return new Response("Server not configured", { status: 503 });
  if (!safeEqual(m[1], secret)) return new Response("Not found", { status: 404 });

  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: cors() });
  if (request.method !== "POST") {
    return new Response("Method not allowed", { status: 405, headers: { Allow: "POST", ...cors() } });
  }

  let body;
  try {
    body = await request.json();
  } catch {
    return json({ jsonrpc: "2.0", id: null, error: { code: -32700, message: "Parse error" } }, 400);
  }

  const ctxObj = { env, ctx };
  if (Array.isArray(body)) {
    const out = (await Promise.all(body.map((b) => rpc(b, ctxObj)))).filter(Boolean);
    return out.length ? json(out) : new Response(null, { status: 202, headers: cors() });
  }
  const out = await rpc(body, ctxObj);
  return out ? json(out) : new Response(null, { status: 202, headers: cors() });
}

async function rpc(req, c) {
  if (!req || typeof req !== "object" || req.jsonrpc !== "2.0" || typeof req.method !== "string") {
    return { jsonrpc: "2.0", id: req?.id ?? null, error: { code: -32600, message: "Invalid request" } };
  }
  const isNotification = !("id" in req);
  const { id, method, params = {} } = req;
  if (isNotification) return null; // notifications/initialized, cancelled, etc.

  const ok = (result) => ({ jsonrpc: "2.0", id, result });
  switch (method) {
    case "initialize": {
      const v = PROTOCOL_VERSIONS.includes(params.protocolVersion) ? params.protocolVersion : PROTOCOL_VERSIONS[0];
      return ok({
        protocolVersion: v,
        capabilities: { tools: { listChanged: false } },
        serverInfo: SERVER_INFO,
        instructions:
          "Live Roblox limited data from Rolimons and Roblox. Values/RAP are in Robux. 'value' is the Rolimons value (falls back to RAP when unvalued).",
      });
    }
    case "ping":
      return ok({});
    case "tools/list":
      return ok({ tools: TOOLS.map(({ run, ...t }) => t) });
    case "tools/call": {
      const tool = TOOLS.find((t) => t.name === params.name);
      if (!tool) return { jsonrpc: "2.0", id, error: { code: -32602, message: `Unknown tool: ${params.name}` } };
      try {
        const data = await tool.run(params.arguments || {}, c);
        return ok({ content: [{ type: "text", text: JSON.stringify(data, null, 1) }], isError: false });
      } catch (e) {
        const text = e instanceof ToolError ? e.message : "Unexpected error: " + msg(e);
        return ok({ content: [{ type: "text", text }], isError: true });
      }
    }
    default:
      return { jsonrpc: "2.0", id, error: { code: -32601, message: `Method not found: ${method}` } };
  }
}

// ---------------------------------------------------------------- tools

const itemRef = { type: ["string", "integer"], description: "Item ID, exact name, or acronym" };
const RO = { readOnlyHint: true, openWorldHint: true };

const TOOLS = [
  {
    name: "search_items",
    description: "Search Roblox limiteds by name or acronym (e.g. 'dominus', 'BIH'). Returns id, value, RAP, demand, trend, projected, rare.",
    inputSchema: {
      type: "object",
      properties: {
        query: { type: "string", description: "Name, partial name, acronym, or item ID" },
        limit: { type: "integer", minimum: 1, maximum: 25, description: "Max results (default 10)" },
      },
      required: ["query"],
    },
    annotations: RO,
    run: searchItems,
  },
  {
    name: "get_item",
    description: "Full Rolimons details for one limited, plus recent value changes when available.",
    inputSchema: { type: "object", properties: { item: itemRef }, required: ["item"] },
    annotations: RO,
    run: getItem,
  },
  {
    name: "evaluate_trade",
    description: "Evaluate a trade: value and RAP totals for each side, difference and %, and risk flags (projected, low demand, falling trend, rare). Repeat an item to count it twice.",
    inputSchema: {
      type: "object",
      properties: {
        give: { type: "array", items: itemRef, description: "Items you give" },
        get: { type: "array", items: itemRef, description: "Items you receive" },
      },
      required: ["give", "get"],
    },
    annotations: RO,
    run: evaluateTrade,
  },
  {
    name: "get_inventory",
    description: "A Roblox user's limited inventory with Rolimons values, RAP and totals. Fails cleanly if the inventory is private.",
    inputSchema: {
      type: "object",
      properties: { username: { type: "string", description: "Roblox username" } },
      required: ["username"],
    },
    annotations: RO,
    run: getInventory,
  },
  {
    name: "get_item_trade_ads",
    description:
      "Rolimons trade ads that offer or request a given item, newest first, from a stored history (up to 48 h, collected every minute) plus the live feed. Each ad includes the value of both sides. By default shows one ad per user.",
    inputSchema: {
      type: "object",
      properties: {
        item: itemRef,
        side: { type: "string", enum: ["any", "offering", "requesting"], description: "Only ads offering the item, only ads requesting it, or both (default any)" },
        hours: { type: "number", minimum: 0.1, maximum: 48, description: "How far back to look (default 24)" },
        limit: { type: "integer", minimum: 1, maximum: 100, description: "Max ads returned (default 30)" },
        one_per_user: { type: "boolean", description: "Keep only each user's newest ad (default true)" },
      },
      required: ["item"],
    },
    annotations: RO,
    run: getItemTradeAds,
  },
  {
    name: "get_value_history",
    description: "Price/RAP history for an item from Roblox resale data, plus Rolimons history when available.",
    inputSchema: { type: "object", properties: { item: itemRef }, required: ["item"] },
    annotations: RO,
    run: getValueHistory,
  },
];

async function searchItems({ query, limit }, c) {
  const q = String(query ?? "").trim().toLowerCase();
  if (!q) throw new ToolError("Please provide a search query.");
  const n = clamp(parseInt(limit) || 10, 1, 25);
  const items = await loadItems(c);
  const words = q.split(/\s+/);
  const scored = [];
  for (const it of items.list) {
    const name = it.name.toLowerCase();
    const acr = (it.acronym || "").toLowerCase();
    let s = 0;
    if (String(it.id) === q) s = 100;
    else if (acr && acr === q) s = 90;
    else if (name === q) s = 85;
    else if (name.startsWith(q)) s = 70;
    else if (name.includes(q)) s = 60;
    else if (words.length > 1 && words.every((w) => name.includes(w))) s = 50;
    else if (acr && acr.startsWith(q) && q.length >= 2) s = 40;
    if (s) scored.push([s, it]);
  }
  scored.sort((a, b) => b[0] - a[0] || b[1].value - a[1].value);
  if (!scored.length) return { query, count: 0, results: [], note: "No matching limiteds found." };
  return { query, count: scored.length, results: scored.slice(0, n).map(([, it]) => summary(it)) };
}

async function getItem({ item }, c) {
  const it = await resolveItem(item, c);
  const out = { ...summary(it), rolimons_url: `https://www.rolimons.com/item/${it.id}` };
  const page = await loadItemPage(it.id, c).catch(() => null);
  if (page) {
    const det = page.item_details_data;
    if (det && typeof det === "object" && !Array.isArray(det)) {
      const extra = {};
      for (const [k, v] of Object.entries(det)) if (v === null || typeof v !== "object") extra[k] = v;
      if (Object.keys(extra).length) out.page_details = extra;
    }
    const vc = page.value_changes;
    if (Array.isArray(vc) && vc.length) out.recent_value_changes = vc.slice(-5);
    const hist = summarizeRoliHistory(page.history_data);
    if (hist?.value_change) out.value_change = hist.value_change;
    if (hist?.rap_change) out.rap_change = hist.rap_change;
  } else {
    out.note = "Extra details/value-change info from the Rolimons item page were unavailable.";
  }
  return out;
}

async function evaluateTrade({ give, get }, c) {
  if (!Array.isArray(give) || !Array.isArray(get)) throw new ToolError("'give' and 'get' must be arrays of item IDs or names.");
  if (!give.length && !get.length) throw new ToolError("Both sides are empty.");
  const unresolved = [];
  const side = async (arr) => {
    const rows = [];
    for (const ref of arr) {
      try {
        rows.push(await resolveItem(ref, c));
      } catch (e) {
        unresolved.push(`${ref}: ${msg(e)}`);
      }
    }
    const value = rows.reduce((a, r) => a + r.value, 0);
    const rap = rows.reduce((a, r) => a + r.rap, 0);
    return {
      items: rows.map((r) => ({ id: r.id, name: r.name, value: r.value, rap: r.rap, flags: flags(r) })),
      total_value: value,
      total_rap: rap,
    };
  };
  const g = await side(give);
  const r = await side(get);
  const dv = r.total_value - g.total_value;
  const dr = r.total_rap - g.total_rap;
  const pct = (d, base) => (base ? round((d / base) * 100, 1) : null);
  const out = {
    give: g,
    get: r,
    value_difference: dv,
    value_difference_pct: pct(dv, g.total_value),
    rap_difference: dr,
    rap_difference_pct: pct(dr, g.total_rap),
    summary:
      dv === 0
        ? "Even on value."
        : `You ${dv > 0 ? "gain" : "lose"} ${fmt(Math.abs(dv))} value (${dv > 0 ? "+" : ""}${pct(dv, g.total_value) ?? "n/a"}%) and ${dr >= 0 ? "gain" : "lose"} ${fmt(Math.abs(dr))} RAP.`,
    warnings: [
      ...r.items.filter((i) => i.flags.length).map((i) => `Receiving ${i.name}: ${i.flags.join(", ")}`),
      ...g.items.filter((i) => i.flags.includes("rare")).map((i) => `Giving away rare item ${i.name}`),
    ],
  };
  if (unresolved.length) out.unresolved = unresolved;
  return out;
}

async function getInventory({ username }, c) {
  const u = String(username ?? "").trim();
  if (!/^[A-Za-z0-9_]{3,20}$/.test(u)) throw new ToolError("That doesn't look like a valid Roblox username.");

  const users = await cachedJson(`user:${u.toLowerCase()}`, LOOKUP_TTL, c, () =>
    httpJson("https://users.roblox.com/v1/usernames/users", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ usernames: [u], excludeBannedUsers: false }),
    })
  );
  const user = users?.data?.[0];
  if (!user) throw new ToolError(`Roblox user "${u}" not found.`);

  const inv = await cachedJson(`inv:${user.id}`, LOOKUP_TTL, c, async () => {
    const all = [];
    let cursor = "";
    for (let page = 0; page < 30; page++) {
      const url = `https://inventory.roblox.com/v1/users/${user.id}/assets/collectibles?limit=100&sortOrder=Asc${cursor ? "&cursor=" + encodeURIComponent(cursor) : ""}`;
      const res = await httpJson(url, {}, { allow: [403] });
      if (res.__status === 403) return { private: true };
      all.push(...(res.data || []));
      cursor = res.nextPageCursor;
      if (!cursor) return { data: all, truncated: false };
    }
    return { data: all, truncated: true };
  });
  if (inv.private) {
    return { user: { id: user.id, username: user.name, display_name: user.displayName }, private: true, note: `${user.name}'s inventory is private, so their limiteds can't be listed.` };
  }

  const items = await loadItems(c);
  const grouped = new Map();
  for (const a of inv.data) {
    const it = items.byId.get(String(a.assetId));
    const key = String(a.assetId);
    const g = grouped.get(key) || {
      id: a.assetId,
      name: it?.name || a.name,
      acronym: it?.acronym || undefined,
      count: 0,
      value: it ? it.value : a.recentAveragePrice || 0,
      rap: it ? it.rap : a.recentAveragePrice || 0,
      demand: it?.demand,
      trend: it?.trend,
      projected: it?.projected || undefined,
      rare: it?.rare || undefined,
      serials: [],
      on_hold: 0,
    };
    g.count++;
    if (a.serialNumber) g.serials.push(a.serialNumber);
    if (a.isOnHold) g.on_hold++;
    grouped.set(key, g);
  }
  const list = [...grouped.values()].sort((a, b) => b.value - a.value);
  for (const g of list) {
    if (!g.serials.length) delete g.serials;
    if (!g.on_hold) delete g.on_hold;
  }
  const totalValue = list.reduce((s, g) => s + g.value * g.count, 0);
  const totalRap = list.reduce((s, g) => s + g.rap * g.count, 0);
  const MAX = 100;
  const out = {
    user: { id: user.id, username: user.name, display_name: user.displayName },
    rolimons_url: `https://www.rolimons.com/player/${user.id}`,
    total_limiteds: inv.data.length,
    unique_items: list.length,
    total_value: totalValue,
    total_rap: totalRap,
    items: list.slice(0, MAX),
  };
  if (list.length > MAX) out.note = `Showing top ${MAX} of ${list.length} unique items by value; totals include everything.`;
  if (inv.truncated) out.warning = "Inventory is very large; only the first 3000 limiteds were counted.";
  return out;
}

async function getItemTradeAds({ item, side = "any", hours = 24, limit = 30, one_per_user = true }, c) {
  const it = await resolveItem(item, c);
  const items = await loadItems(c);
  const info = (id) => items.byId.get(String(id));
  const name = (id) => info(id)?.name || String(id);
  const total = (ids) => ids.reduce((s, id) => s + (info(id)?.value || 0), 0);
  const id = String(it.id);
  const now = Date.now() / 1000;
  const since = Math.floor(now - clamp(Number(hours) || 24, 0.1, 48) * 3600);
  limit = clamp(Math.floor(Number(limit) || 30), 1, 100);
  const out = { item: { id: it.id, name: it.name, value: it.value }, ads: [] };

  // Live window (last few minutes) — also fed into the store so nothing is missed between cron runs.
  let live = [];
  try {
    const recent = await cachedJson("recentads", ADS_TTL, c, () => httpJson("https://api.rolimons.com/tradeads/v1/getrecentads"));
    live = (recent.trade_ads || []).filter(Array.isArray);
  } catch (e) {
    out.recent_ads_error = "Couldn't load recent trade ads: " + msg(e);
  }

  let stored = [];
  if (c.env?.ADS) {
    try {
      const store = adStore(c.env);
      if (live.length) await store.fetch("https://ads/ingest", { method: "POST", body: JSON.stringify({ ads: live }) });
      const res = await (await store.fetch("https://ads/query", { method: "POST", body: JSON.stringify({ item: id, since }) })).json();
      stored = res.ads || [];
      if (res.oldest) out.history_covers_minutes = Math.round((now - res.oldest) / 60);
    } catch (e) {
      out.history_error = "Ad history unavailable: " + msg(e);
    }
  }

  const seenAds = new Set();
  const seenUsers = new Set();
  const all = [...stored, ...live].sort((a, b) => (b[1] || 0) - (a[1] || 0));
  let matched = 0;
  for (const [adId, ts, userId, username, offer = {}, request = {}] of all) {
    if (seenAds.has(adId) || (ts && ts < since)) continue;
    seenAds.add(adId);
    const offerIds = (offer.items || []).map(String);
    const reqIds = (request.items || []).map(String);
    const adSide = offerIds.includes(id) ? "offering" : reqIds.includes(id) ? "requesting" : null;
    if (!adSide || (side !== "any" && side !== adSide)) continue;
    matched++;
    const userKey = userId ?? username;
    if (one_per_user && seenUsers.has(userKey)) continue;
    seenUsers.add(userKey);
    if (out.ads.length >= limit) continue;
    out.ads.push({
      ad_id: adId,
      minutes_ago: ts ? Math.max(0, Math.round((now - ts) / 60)) : undefined,
      user: username,
      user_id: userId,
      side: adSide,
      offer: { items: offerIds.map(name), value: total(offerIds), robux: offer.robux || undefined },
      request: { items: reqIds.map(name), value: total(reqIds), tags: request.tags?.length ? request.tags : undefined, robux: request.robux || undefined },
    });
  }
  out.matching_ads = matched;
  out.unique_users = seenUsers.size;
  if (!c.env?.ADS) out.note_history = "Ad history store isn't configured; only the live few-minute window is searched.";

  // Item page may embed its own ad list; include it if one is found.
  const page = await loadItemPage(it.id, c).catch(() => null);
  if (page) {
    for (const [k, v] of Object.entries(page)) {
      if (/trade_?ads?/i.test(k) && v && (Array.isArray(v) ? v.length : Object.keys(v).length)) {
        out.item_page_ads = Array.isArray(v) ? v.slice(0, 20) : v;
        break;
      }
    }
  }
  out.count = out.ads.length;
  if (!out.ads.length && !out.item_page_ads) out.note = "No recent trade ads involving this item were found.";
  out.rolimons_trade_ads_url = `https://www.rolimons.com/item/${it.id}`;
  return out;
}

async function getValueHistory({ item }, c) {
  const it = await resolveItem(item, c);
  const out = { item: summary(it) };

  try {
    const rd = await cachedJson(`resale:${it.id}`, LOOKUP_TTL, c, () => httpJson(`https://economy.roblox.com/v1/assets/${it.id}/resale-data`));
    const pts = (rd.priceDataPoints || [])
      .map((p) => ({ date: String(p.date).slice(0, 10), price: p.value }))
      .sort((a, b) => a.date.localeCompare(b.date));
    const vol = rd.volumeDataPoints || [];
    out.roblox = {
      recent_average_price: rd.recentAveragePrice,
      original_price: rd.originalPrice,
      stock: rd.assetStock,
      remaining: rd.numberRemaining,
      total_sales: rd.sales,
      data_points: pts.length,
      change_30d: changeOver(pts, 30),
      change_90d: changeOver(pts, 90),
      sales_last_30d: sumRecent(vol, 30),
      price_history: downsample(pts, 40),
    };
  } catch (e) {
    out.roblox_error = "Roblox resale data unavailable: " + msg(e);
  }

  const page = await loadItemPage(it.id, c).catch(() => null);
  const hist = page && summarizeRoliHistory(page.history_data);
  if (hist) out.rolimons = hist;
  else out.rolimons_note = "Rolimons history wasn't available from the item page.";
  return out;
}

// ---------------------------------------------------------------- data

async function loadItems(c) {
  const raw = await cachedJson("itemdetails", ITEMS_TTL, c, async () => {
    const r = await httpJson("https://api.rolimons.com/items/v2/itemdetails");
    if (!r?.success || !r.items) throw new ToolError("Rolimons item list returned an unexpected response.");
    return r.items;
  });
  if (mem.parsed && mem.parsed.raw === raw) return mem.parsed;
  const list = [];
  const byId = new Map();
  for (const [id, a] of Object.entries(raw)) {
    if (!Array.isArray(a)) continue;
    const [name, acronym, rap, value, defaultValue, demand, trend, projected, hyped, rare] = a;
    const it = {
      id: Number(id),
      name: String(name),
      acronym: acronym || "",
      rap: Math.max(0, rap ?? 0),
      rolimons_value: value != null && value >= 0 ? value : null,
      value: Math.max(0, defaultValue ?? (value >= 0 ? value : rap) ?? 0),
      demand: DEMAND[demand] ?? "None",
      demandRaw: demand ?? -1,
      trend: TREND[trend] ?? "None",
      trendRaw: trend ?? -1,
      projected: projected === 1,
      hyped: hyped === 1,
      rare: rare === 1,
    };
    list.push(it);
    byId.set(String(id), it);
  }
  const byName = new Map();
  const byAcr = new Map();
  for (const it of list) {
    byName.set(it.name.toLowerCase(), it);
    if (it.acronym) {
      const k = it.acronym.toLowerCase();
      const prev = byAcr.get(k);
      if (!prev || it.value > prev.value) byAcr.set(k, it);
    }
  }
  mem.parsed = { raw, list, byId, byName, byAcr };
  return mem.parsed;
}

async function resolveItem(ref, c) {
  const s = String(ref ?? "").trim();
  if (!s) throw new ToolError("Missing item ID or name.");
  const items = await loadItems(c);
  const q = s.toLowerCase();
  const hit = items.byId.get(s) || items.byName.get(q) || items.byAcr.get(q);
  if (hit) return hit;
  const partial = items.list.filter((it) => it.name.toLowerCase().includes(q));
  if (partial.length === 1) return partial[0];
  if (partial.length > 1) {
    partial.sort((a, b) => b.value - a.value);
    throw new ToolError(
      `"${s}" matches ${partial.length} items, e.g. ${partial.slice(0, 5).map((p) => `${p.name} (${p.id})`).join("; ")}. Use the item ID.`
    );
  }
  throw new ToolError(`No limited found for "${s}". Try search_items.`);
}

async function loadItemPage(id, c) {
  return cachedJson(`page:${id}`, LOOKUP_TTL, c, async () => {
    const html = await httpText(`https://www.rolimons.com/item/${id}`);
    const vars = {};
    for (const name of ["item_details_data", "history_data", "value_changes", "sales_data", "trade_ads", "item_trade_ads", "recent_trade_ads"]) {
      const v = extractJsVar(html, name);
      if (v !== undefined) vars[name] = v;
    }
    return vars;
  });
}

function summary(it) {
  const o = {
    id: it.id,
    name: it.name,
    acronym: it.acronym || undefined,
    value: it.value,
    rap: it.rap,
    valued: it.rolimons_value != null,
    demand: it.demand,
    trend: it.trend,
    projected: it.projected,
    rare: it.rare,
  };
  if (it.hyped) o.hyped = true;
  return o;
}

function flags(it) {
  const f = [];
  if (it.projected) f.push("projected");
  if (it.demandRaw === 0 || it.demandRaw === 1) f.push(`${it.demand.toLowerCase()} demand`);
  if (it.trendRaw === 0) f.push("falling trend");
  if (it.trendRaw === 1) f.push("unstable trend");
  if (it.rare) f.push("rare");
  if (it.hyped) f.push("hyped");
  if (it.rolimons_value == null) f.push("unvalued (RAP used)");
  return f;
}

function summarizeRoliHistory(h) {
  if (!h || typeof h !== "object" || Array.isArray(h)) return null;
  const ts = h.timestamp || h.timestamps;
  if (!Array.isArray(ts) || !ts.length) return null;
  const date = (t) => new Date((t > 1e12 ? t : t * 1000)).toISOString().slice(0, 10);
  const out = { points: ts.length, from: date(ts[0]), to: date(ts[ts.length - 1]) };
  const series = {};
  for (const [k, v] of Object.entries(h)) {
    if (k === "timestamp" || k === "timestamps" || !Array.isArray(v) || v.length !== ts.length) continue;
    if (!v.every((x) => x === null || typeof x === "number")) continue;
    series[k] = v;
  }
  if (!Object.keys(series).length) return null;
  const idx = downsampleIdx(ts.length, 30);
  out.history = idx.map((i) => {
    const row = { date: date(ts[i]) };
    for (const [k, v] of Object.entries(series)) row[k] = v[i];
    return row;
  });
  const pts = (k) => ts.map((t, i) => ({ date: date(t), price: series[k]?.[i] })).filter((p) => typeof p.price === "number");
  if (series.value) out.value_change = { "30d": changeOver(pts("value"), 30), "90d": changeOver(pts("value"), 90) };
  if (series.rap) out.rap_change = { "30d": changeOver(pts("rap"), 30), "90d": changeOver(pts("rap"), 90) };
  return out;
}

// ---------------------------------------------------------------- fetch + cache

const mem = { map: new Map(), parsed: null };

async function cachedJson(key, ttl, c, loader) {
  const now = Date.now();
  const m = mem.map.get(key);
  if (m && m.exp > now) return m.val;

  const cache = globalThis.caches?.default;
  const ckey = new Request(`https://rolimons-mcp.cache/${encodeURIComponent(key)}`);
  if (cache) {
    try {
      const hit = await cache.match(ckey);
      if (hit) {
        const val = await hit.json();
        mem.map.set(key, { val, exp: now + ttl * 1000 });
        return val;
      }
    } catch {}
  }

  const val = await loader();
  if (mem.map.size > 300) mem.map.clear();
  mem.map.set(key, { val, exp: now + ttl * 1000 });
  if (cache) {
    const res = new Response(JSON.stringify(val), {
      headers: { "content-type": "application/json", "cache-control": `public, max-age=${ttl}` },
    });
    const p = cache.put(ckey, res).catch(() => {});
    if (c?.ctx?.waitUntil) c.ctx.waitUntil(p);
  }
  return val;
}

async function httpFetch(url, init = {}, { allow = [] } = {}) {
  const host = new URL(url).hostname;
  for (let attempt = 0; ; attempt++) {
    let res;
    try {
      res = await fetch(url, {
        ...init,
        headers: { "user-agent": UA, accept: "application/json, text/html;q=0.9", ...(init.headers || {}) },
        signal: AbortSignal.timeout(12000),
      });
    } catch (e) {
      throw new ToolError(`Couldn't reach ${host} (${e?.name === "TimeoutError" ? "timed out" : msg(e)}).`);
    }
    if (res.status === 429 && attempt < 2) {
      const ra = parseFloat(res.headers.get("retry-after"));
      await sleep(Number.isFinite(ra) ? Math.min(ra, 5) * 1000 : 1000 * (attempt + 1));
      continue;
    }
    if (res.ok || allow.includes(res.status)) return res;
    if (res.status === 429) throw new ToolError(`${host} is rate-limiting requests right now. Try again in a minute.`);
    if (res.status === 404) throw new ToolError(`${host} returned 404 (not found).`);
    if (res.status === 401 || res.status === 403) throw new ToolError(`${host} refused the request (HTTP ${res.status}).`);
    throw new ToolError(`${host} returned HTTP ${res.status}.`);
  }
}

async function httpJson(url, init, opts) {
  const res = await httpFetch(url, init, opts);
  if (opts?.allow?.includes(res.status) && !res.ok) return { __status: res.status };
  try {
    return await res.json();
  } catch {
    throw new ToolError(`${new URL(url).hostname} returned invalid JSON.`);
  }
}

async function httpText(url) {
  return (await httpFetch(url)).text();
}

// ---------------------------------------------------------------- helpers

// Find `var|let|const NAME = <json>` in HTML and parse the JSON literal.
function extractJsVar(html, name) {
  const re = new RegExp(`(?:var|let|const)\\s+${name}\\s*=\\s*`, "g");
  const m = re.exec(html);
  if (!m) return undefined;
  let i = m.index + m[0].length;
  const open = html[i];
  if (open !== "{" && open !== "[") return undefined;
  let depth = 0;
  let inStr = null;
  for (let j = i; j < html.length && j < i + 5_000_000; j++) {
    const ch = html[j];
    if (inStr) {
      if (ch === "\\") j++;
      else if (ch === inStr) inStr = null;
      continue;
    }
    if (ch === '"' || ch === "'") inStr = ch;
    else if (ch === "{" || ch === "[") depth++;
    else if (ch === "}" || ch === "]") {
      if (--depth === 0) {
        try {
          return JSON.parse(html.slice(i, j + 1));
        } catch {
          return undefined;
        }
      }
    }
  }
  return undefined;
}

function changeOver(pts, days) {
  if (!pts.length) return null;
  const last = pts[pts.length - 1];
  const cutoff = new Date(new Date(last.date).getTime() - days * 864e5).toISOString().slice(0, 10);
  const base = pts.find((p) => p.date >= cutoff);
  if (!base || base === last || !base.price) return null;
  const d = last.price - base.price;
  return { from: base.price, to: last.price, change: d, pct: round((d / base.price) * 100, 1) };
}

function sumRecent(vol, days) {
  if (!vol.length) return null;
  const dates = vol.map((v) => new Date(v.date).getTime());
  const end = Math.max(...dates);
  return vol.reduce((s, v, i) => (dates[i] > end - days * 864e5 ? s + (v.value || 0) : s), 0);
}

function downsampleIdx(n, max) {
  if (n <= max) return [...Array(n).keys()];
  const step = (n - 1) / (max - 1);
  return [...new Set(Array.from({ length: max }, (_, k) => Math.round(k * step)))];
}

function downsample(arr, max) {
  return downsampleIdx(arr.length, max).map((i) => arr[i]);
}

function safeEqual(a, b) {
  if (a.length !== b.length) return false;
  let r = 0;
  for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return r === 0;
}

function json(obj, status = 200) {
  return new Response(JSON.stringify(obj), { status, headers: { "content-type": "application/json", ...cors() } });
}

function cors() {
  return {
    "access-control-allow-origin": "*",
    "access-control-allow-methods": "POST, OPTIONS",
    "access-control-allow-headers": "content-type, accept, mcp-protocol-version, mcp-session-id",
  };
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const clamp = (n, a, b) => Math.min(b, Math.max(a, n));
const round = (n, d) => Math.round(n * 10 ** d) / 10 ** d;
const fmt = (n) => n.toLocaleString("en-US");
const msg = (e) => (e && e.message) || String(e);
