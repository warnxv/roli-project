"""Temporary: Rolimons item trade ads page layout and recent-ads paging."""
import json, re, urllib.request, urllib.error

UA = {"User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 Safari/604.1"}

def get(url):
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=30) as r:
            return r.status, r.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()[:200]

for item in [527365852, 2528066922]:
    s, body = get(f"https://www.rolimons.com/itemtrades/{item}")
    html = body.decode(errors="replace")
    print("ITEMTRADES", item, s, len(html))
    for m in re.finditer(r"var\s+(\w+)\s*=\s*", html):
        name = m.group(1)
        snippet = html[m.end():m.end() + 700].replace("\n", " ")
        if any(k in name.lower() for k in ["ad", "trade", "item", "player", "data"]):
            print("  VAR", name, "=", snippet[:700])

base = "https://api.rolimons.com/tradeads/v1/getrecentads"
for q in ["", "?limit=500", "?count=500", "?page=2", "?offset=100", "?before=0", "?max=500"]:
    s, body = get(base + q)
    try:
        d = json.loads(body); ads = d.get("trade_ads", [])
        times = [a[1] for a in ads]
        print("RECENT", q or "(none)", s, "count", d.get("trade_ad_count"), "len", len(ads),
              "first id", ads[0][0] if ads else None, "span min", round((max(times) - min(times)) / 60, 1) if times else None)
    except Exception as e:
        print("RECENT", q, s, "err", e, body[:100])
