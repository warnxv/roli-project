"""Temporary: find Rolimons market activity and trade ad endpoints and print their structure."""
import json, re, urllib.request, urllib.error

UA = {"User-Agent": "Mozilla/5.0 (RoliTest-CI)", "Accept": "*/*"}

def fetch(url):
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=30) as r:
            return r.status, r.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()[:200]
    except Exception as e:
        return f"ERR {e}", b""

def shape(v, depth=0):
    if isinstance(v, dict):
        if depth > 2: return "{...}"
        keys = list(v.keys())
        sample = {k: shape(v[k], depth + 1) for k in keys[:3]}
        return {"_keys(%d)" % len(keys): keys[:15], "_sample": sample}
    if isinstance(v, list):
        return [shape(x, depth + 1) for x in v[:3]] + ([f"...({len(v)} total)"] if len(v) > 3 else [])
    return v

# 1. Docs page: list every API URL it mentions
for page in ["https://www.rolimons.com/api", "https://www.rolimons.com/apidocs"]:
    s, body = fetch(page)
    text = body.decode(errors="replace")
    urls = sorted(set(re.findall(r"https?://api\.rolimons\.com/[A-Za-z0-9_/\-{}.]+", text)))
    print("DOCS", page, s, len(text), urls)
    for m in re.finditer(r"(?i)(activity|recent ?ads|trade ?ads|sales)", text):
        print("  ctx:", re.sub(r"\s+", " ", text[max(0, m.start()-150):m.end()+150]))
        break

# 2. Probe candidates
candidates = [
    "https://api.rolimons.com/tradeads/v1/getrecentads",
    "https://api.rolimons.com/market/v1/dealactivity",
    "https://api.rolimons.com/market/v1/activity",
    "https://api.rolimons.com/market/v1/recentsales",
    "https://api.rolimons.com/items/v1/marketactivity",
    "https://api.rolimons.com/items/v1/recentsales",
    "https://www.rolimons.com/api/activity",
    "https://www.rolimons.com/api/activity2",
]
for url in candidates:
    s, body = fetch(url)
    try:
        d = json.loads(body)
        print("PROBE", url, s, json.dumps(shape(d))[:1500])
    except Exception:
        print("PROBE", url, s, "non-json", body[:120])
