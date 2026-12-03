"""Temporary: look for an item value/price history source."""
import json, re, urllib.request, urllib.error

UA = {"User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 Safari/605.1.15", "Accept": "*/*"}

def fetch(url):
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=30) as r:
            return r.status, r.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()[:300]
    except Exception as e:
        return f"ERR {e}", b""

def brief(body):
    try:
        d = json.loads(body)
    except Exception:
        return "non-json " + repr(body[:150])
    def shape(v, depth=0):
        if isinstance(v, dict):
            return {k: shape(x, depth + 1) for k, x in list(v.items())[:12]} if depth < 3 else "{..}"
        if isinstance(v, list):
            return [shape(x, depth + 1) for x in v[:2]] + ([f"..({len(v)})"] if len(v) > 2 else [])
        return v
    return json.dumps(shape(d))[:1500]

ID = 527365852  # Dominus Praefectus
for url in [
    f"https://api.rolimons.com/items/v1/itemhistory/{ID}",
    f"https://api.rolimons.com/items/v1/history/{ID}",
    f"https://api.rolimons.com/items/v2/itemhistory/{ID}",
    f"https://api.rolimons.com/items/v1/itemdetails/{ID}",
    f"https://api.rolimons.com/itemhistory/v1/{ID}",
    f"https://economy.roblox.com/v1/assets/{ID}/resale-data",
    f"https://apis.roblox.com/marketplace-sales/v1/item/{ID}/resale-data",
]:
    s, body = fetch(url)
    print("PROBE", url, s, brief(body))

s, body = fetch(f"https://www.rolimons.com/item/{ID}")
html = body.decode(errors="replace")
print("ITEMPAGE status", s, "len", len(html))
for m in re.finditer(r"var\s+(\w*(?:history|chart|data)\w*)\s*=\s*", html, re.I):
    start = m.end()
    print("  VAR", m.group(1), html[start:start + 300].replace("\n", " "))
for m in re.finditer(r"api\.rolimons\.com/[A-Za-z0-9_/\-]+", html):
    print("  APIURL", m.group(0))
