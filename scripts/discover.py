"""Temporary: layout of the history embedded in Rolimons item pages, and Roblox resale-data."""
import json, re, urllib.request

UA = {"User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 Safari/604.1"}

def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=30) as r:
        return r.status, r.headers.get("content-type"), r.read()

def var_json(html, name):
    m = re.search(r"var\s+" + name + r"\s*=\s*", html)
    if not m: return None
    i = m.end(); opener = html[i]; closer = {"{": "}", "[": "]"}[opener]; depth = 0
    for j in range(i, len(html)):
        c = html[j]
        if c == opener: depth += 1
        elif c == closer:
            depth -= 1
            if depth == 0: return json.loads(html[i:j + 1])

for item in [527365852, 1028606, 2528066922]:
    s, ct, body = get(f"https://www.rolimons.com/item/{item}")
    html = body.decode(errors="replace")
    print("PAGE", item, s, ct, len(html))
    h = var_json(html, "history_data")
    if h:
        print("  history keys", {k: (len(v) if isinstance(v, list) else v) for k, v in h.items()})
        for k, v in h.items():
            if isinstance(v, list): print("   ", k, "first", v[:3], "last", v[-3:])
    vc = var_json(html, "value_changes")
    if vc is not None:
        print("  value_changes", len(vc), "types", sorted({x[1] for x in vc}), "first", vc[:6], "last", vc[-3:])
    s, ct, body = get(f"https://economy.roblox.com/v1/assets/{item}/resale-data")
    d = json.loads(body)
    p = d.get("priceDataPoints", [])
    print("  resale", s, "rap", d.get("recentAveragePrice"), "points", len(p), "newest", p[:2], "oldest", p[-2:])
