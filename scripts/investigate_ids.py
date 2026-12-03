"""Temporary diagnostic: confirm which owned collectibles Roblox still reports as limited."""
import json, urllib.request, urllib.error

ASSETS = [2528066922]  # Catrin mask (retry after 429)
import time

def get(url):
    req = urllib.request.Request(url, headers={"Accept": "application/json", "User-Agent": "RoliTest-CI"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, json.loads(r.read() or b"null")
    except urllib.error.HTTPError as e:
        return e.code, e.read()[:300].decode(errors="replace")

for a in ASSETS:
  for attempt in range(4):
    if attempt: time.sleep(20)
    s, d = get(f"https://economy.roblox.com/v2/assets/{a}/details")
    if isinstance(d, dict):
      d = {k: d.get(k) for k in ["AssetId", "Name", "AssetTypeId", "IsLimited", "IsLimitedUnique",
                                   "CollectibleItemId", "CollectiblesItemDetails"]}
    print("limited check: attempt", attempt, s, json.dumps(d)[:600])
    if s == 200: break
