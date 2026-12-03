"""Temporary CI check for the Search Players endpoints (status and structure only)."""
import json, urllib.request, urllib.error

def call(url, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method="POST" if body is not None else "GET",
                                 headers={"Accept": "application/json", "Content-Type": "application/json",
                                          "User-Agent": "RoliTest-CI"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, json.loads(r.read())
    except urllib.error.HTTPError as e:
        return e.code, e.read()[:200].decode(errors="replace")

for name in ["builderman", "Builderman", "zz_no_such_player_rolitest_123"]:
    s, d = call("https://users.roblox.com/v1/usernames/users", {"usernames": [name], "excludeBannedUsers": False})
    print("username lookup", repr(name), s, d if isinstance(d, str) else [(x["id"], x["name"]) for x in d["data"]])

s, d = call("https://users.roblox.com/v1/usernames/users", {"usernames": ["builderman"], "excludeBannedUsers": False})
uid = d["data"][0]["id"]
s, d = call(f"https://inventory.roblox.com/v1/users/{uid}/assets/collectibles?sortOrder=Asc&limit=100")
print("builderman collectibles", s, d if isinstance(d, str) else (len(d["data"]), bool(d.get("nextPageCursor"))))
