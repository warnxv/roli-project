"""Temporary: print the full layout of Rolimons trade ads and deal activity entries."""
import json, urllib.request

def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (RoliTest-CI)"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read())

ads = get("https://api.rolimons.com/tradeads/v1/getrecentads")
print("ADS count", ads["trade_ad_count"], "len", len(ads["trade_ads"]))
for ad in ads["trade_ads"][:4]:
    ad = list(ad); ad[3] = "<username>"
    print("AD", json.dumps(ad))
tags = set(); robux = 0
for ad in ads["trade_ads"]:
    for side in ad[4:6]:
        if isinstance(side, dict):
            tags.update(side.get("tags", []) or []); robux += 1 if side.get("robux") else 0
            tags.add("keys:" + ",".join(sorted(side.keys())))
print("AD side keys/tags seen", sorted(map(str, tags)), "robux sides", robux)

act = get("https://api.rolimons.com/market/v1/dealactivity")
print("ACT len", len(act["activities"]), "types", sorted({a[1] for a in act["activities"]}))
for a in act["activities"]:
    print("ACT", json.dumps(a))
