"""Temporary diagnostic: compare the classic Red Goof face ID with its migrated Dynamic Head ID."""
import json, urllib.request, urllib.error

USER = 3189935095
IDS = {"classic face": 1191125008, "dynamic head": 50309297008292}

def get(url):
    req = urllib.request.Request(url, headers={"Accept": "application/json", "User-Agent": "RoliTest-CI"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, json.loads(r.read() or b"null")
    except urllib.error.HTTPError as e:
        body = e.read()[:300]
        return e.code, body.decode(errors="replace")
    except Exception as e:
        return f"ERR {e}", None

def show(label, url, pick=None):
    s, d = get(url)
    if pick and isinstance(d, dict):
        try: d = pick(d)
        except Exception as e: d = f"(pick failed: {e}) {str(d)[:300]}"
    print(f"{label}: {s} {json.dumps(d)[:700] if not isinstance(d, str) else d}")

for name, i in IDS.items():
    print(f"===== {name} {i} =====")
    show("economy asset details", f"https://economy.roblox.com/v2/assets/{i}/details",
         lambda d: {k: d.get(k) for k in ["AssetId", "Name", "AssetTypeId", "IsLimited", "IsLimitedUnique",
                                          "IsForSale", "Remaining", "CollectibleItemId", "CollectiblesItemDetails",
                                          "SaleLocation", "Created", "Updated"]})
    show("catalog bundles containing asset", f"https://catalog.roblox.com/v1/assets/{i}/bundles?limit=10")
    show("catalog bundle details (as bundle id)", f"https://catalog.roblox.com/v1/bundles/{i}/details",
         lambda d: {k: d.get(k) for k in ["id", "name", "bundleType", "items", "collectibleItemDetail"]})
    for t in ["Asset", "Bundle"]:
        show(f"is-owned {t}", f"https://inventory.roblox.com/v1/users/{USER}/items/{t}/{i}/is-owned")
        show(f"owned instances {t}", f"https://inventory.roblox.com/v1/users/{USER}/items/{t}/{i}")
    show("asset thumbnail", f"https://thumbnails.roblox.com/v1/assets?assetIds={i}&size=150x150&format=Png",
         lambda d: [(x.get("state"), bool(x.get("imageUrl"))) for x in d["data"]])
    show("bundle thumbnail", f"https://thumbnails.roblox.com/v1/bundles/thumbnails?bundleIds={i}&size=150x150&format=Png",
         lambda d: [(x.get("state"), bool(x.get("imageUrl"))) for x in d["data"]])

print("===== Rolimons =====")
s, d = get("https://api.rolimons.com/items/v2/itemdetails")
if isinstance(d, dict):
    items = d["items"]
    for name, i in IDS.items():
        print(f"rolimons itemdetails {name}:", items.get(str(i)))
    print("rolimons entries named like 'Goof':", [(k, v[0]) for k, v in items.items() if "goof" in str(v[0]).lower()])
show("rolimons playerassets", f"https://api.rolimons.com/players/v1/playerassets/{USER}",
     lambda d: {"success": d.get("success"), "playerPrivacyEnabled": d.get("playerPrivacyEnabled"),
                "assets": {k: len(v) for k, v in (d.get("playerAssets") or {}).items()},
                "has classic": str(IDS["classic face"]) in (d.get("playerAssets") or {}),
                "has dynamic": str(IDS["dynamic head"]) in (d.get("playerAssets") or {}),
                "holds": d.get("holds")})

print("===== Collectibles endpoint, all asset types =====")
show("collectibles", f"https://inventory.roblox.com/v1/users/{USER}/assets/collectibles?sortOrder=Asc&limit=100",
     lambda d: [(x["assetId"], x["name"], x["userAssetId"], x.get("serialNumber")) for x in d["data"]])
# Asset type 79 = DynamicHead, 18 = Face
for t in [18, 79]:
    show(f"inventory v2 assetType {t}", f"https://inventory.roblox.com/v2/users/{USER}/inventory/{t}?limit=100&sortOrder=Asc",
         lambda d: [(x.get("assetId"), x.get("assetName"), x.get("userAssetId"), x.get("serialNumber"), x.get("collectibleItemInstanceId")) for x in d.get("data", [])])
