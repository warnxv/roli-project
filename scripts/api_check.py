"""Temporary CI check: confirm the public APIs the app uses respond in the expected shape.
Prints status codes and structure only."""
import json, sys, urllib.request, urllib.error

USER = 3189935095

def get(url):
    req = urllib.request.Request(url, headers={"Accept": "application/json", "User-Agent": "RoliTest-CI"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, json.loads(r.read())
    except urllib.error.HTTPError as e:
        return e.code, None
    except Exception as e:
        return f"ERR {e}", None

s, d = get(f"https://users.roblox.com/v1/users/{USER}")
print("users:", s, sorted(d.keys()) if d else None)

s, d = get(f"https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds={USER}&size=150x150&format=Png&isCircular=false")
print("headshot:", s, d and {k: (v if k != "imageUrl" else bool(v)) for k, v in d["data"][0].items()})

s, d = get(f"https://inventory.roblox.com/v1/users/{USER}/assets/collectibles?sortOrder=Asc&limit=100")
asset_ids = []
if d:
    asset_ids = [x["assetId"] for x in d["data"]]
    print("collectibles:", s, "count(page1)=", len(d["data"]), "next=", bool(d.get("nextPageCursor")),
          "keys=", sorted(d["data"][0].keys()) if d["data"] else None)
    for x in d["data"]:
        s2, o = get(f"https://inventory.roblox.com/v1/users/{USER}/items/Asset/{x['assetId']}/is-owned")
        print("  owned item:", x["name"], "| assetId", x["assetId"], "| userAssetId", x["userAssetId"],
              "| serial", x.get("serialNumber"), "| onHold", x.get("isOnHold"), "| is-owned:", s2, o)
else:
    print("collectibles:", s)

if asset_ids:
    ids = ",".join(map(str, asset_ids[:5]))
    s, d = get(f"https://thumbnails.roblox.com/v1/assets?assetIds={ids}&returnPolicy=PlaceHolder&size=150x150&format=Png&isCircular=false")
    print("asset thumbs:", s, d and [(x.get("state"), bool(x.get("imageUrl"))) for x in d["data"]])

s, d = get("https://api.rolimons.com/items/v2/itemdetails")
if d:
    items = d.get("items", {})
    sample = next(iter(items.items()))
    print("rolimons:", s, "success=", d.get("success"), "item_count=", d.get("item_count"), "sample=", sample)
    owned = [str(a) for a in asset_ids]
    print("owned found in rolimons:", sum(a in items for a in owned), "/", len(owned),
          "with value:", sum(1 for a in owned if a in items and items[a][3] not in (-1, None)))
else:
    print("rolimons:", s)
