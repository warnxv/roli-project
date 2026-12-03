#!/usr/bin/env python3
"""Posts new Rolimons trade ads that request one of my items to a Discord webhook.

Run by .github/workflows/ad-alerts.yml every 10 minutes. No secrets in here: the webhook URL
comes from the DISCORD_WEBHOOK_URL environment variable (a GitHub secret).
Any failure is logged and skipped; it never retries in a loop and never posts the same ad twice.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

USER_ID = 3189935095
STATE_FILE = sys.argv[1] if len(sys.argv) > 1 else "state/ad_alerts.json"
PAGE_DELAY = 3          # seconds between Rolimons item pages
MAX_POSTS = 8           # per run; anything beyond is summarised in one message
MAX_REMEMBERED = 5000
DRY_RUN = os.environ.get("DRY_RUN") == "1"   # CI test: print instead of posting
UA = "Mozilla/5.0 (X11; Linux x86_64) RoliTest-ad-alerts"
TAGS = {1: "Any", 2: "Demand", 3: "Rares", 4: "Robux", 5: "Upgrade", 6: "Downgrade",
        7: "Rap", 8: "Wishlist", 9: "Projecteds", 10: "Adds"}


def log(msg):
    print(msg, flush=True)


def get(url, as_json=True):
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "*/*"})
    with urllib.request.urlopen(req, timeout=30) as r:
        body = r.read().decode("utf-8", "replace")
    return json.loads(body) if as_json else body


def js_variable(html, name):
    """JSON value of `var name = ...` embedded in a page (skips e.g. name_note)."""
    start = 0
    while True:
        i = html.find("var " + name, start)
        if i < 0:
            return None
        j = i + 4 + len(name)
        if j < len(html) and html[j] in " =":
            break
        start = j
    k = html.find("=", j)
    begin = k + 1
    while begin < len(html) and html[begin] in " \t\r\n":
        begin += 1
    if begin >= len(html) or html[begin] not in "[{":
        return None
    depth, in_str, esc = 0, False, False
    for pos in range(begin, len(html)):
        c = html[pos]
        if in_str:
            if esc:
                esc = False
            elif c == "\\":
                esc = True
            elif c == '"':
                in_str = False
        elif c == '"':
            in_str = True
        elif c in "[{":
            depth += 1
        elif c in "]}":
            depth -= 1
            if depth == 0:
                return json.loads(html[begin:pos + 1])
    return None


def parse_ad(row):
    """[adId, ts, userId, username, offer{items,robux}, request{items,tags,robux}] -> dict"""
    try:
        ad_id, ts, uid, name, offer, request = row[:6]
        return {"id": int(ad_id), "ts": int(ts), "user_id": int(uid), "username": str(name),
                "offer": offer or {}, "request": request or {}}
    except Exception:
        return None


def fresh_state():
    return {"seeded": False, "alerted": [], "not_limited": [], "checked": []}


def load_state():
    try:
        with open(STATE_FILE) as f:
            state = json.load(f)
        for key, value in fresh_state().items():
            state.setdefault(key, value)
        return state
    except FileNotFoundError:
        return fresh_state()
    except Exception as e:
        log(f"state unreadable ({e}), starting fresh")
        return fresh_state()


def save_state(state):
    os.makedirs(os.path.dirname(STATE_FILE) or ".", exist_ok=True)
    state["alerted"] = state["alerted"][-MAX_REMEMBERED:]
    with open(STATE_FILE, "w") as f:
        json.dump(state, f, separators=(",", ":"))


def owned_items():
    """Asset IDs from Roblox collectibles (all pages). None if it can't be read."""
    owned, cursor = {}, ""
    for _ in range(50):
        url = (f"https://inventory.roblox.com/v1/users/{USER_ID}/assets/collectibles"
               f"?sortOrder=Asc&limit=100" + (f"&cursor={cursor}" if cursor else ""))
        try:
            page = get(url)
        except urllib.error.HTTPError as e:
            log(f"collectibles HTTP {e.code}; skipping this run")
            return None
        except Exception as e:
            log(f"collectibles failed ({e}); skipping this run")
            return None
        for entry in page.get("data", []):
            asset_id = int(entry["assetId"])
            owned[asset_id] = owned.get(asset_id, 0) + 1
        cursor = page.get("nextPageCursor") or ""
        if not cursor:
            break
    return owned


def filter_limiteds(owned, state):
    """Drop migrated classic faces the collectibles endpoint still returns (checked once, remembered)."""
    not_limited, checked = set(state["not_limited"]), set(state["checked"])
    for asset_id in owned:
        if asset_id in checked:
            continue
        try:
            d = get(f"https://economy.roblox.com/v2/assets/{asset_id}/details")
            if not (d.get("IsLimited") or d.get("IsLimitedUnique") or d.get("CollectibleItemId")):
                not_limited.add(asset_id)
            checked.add(asset_id)
        except urllib.error.HTTPError as e:
            log(f"limited check {asset_id}: HTTP {e.code}; keeping it, will check next run")
            if e.code == 429:
                break
        except Exception as e:
            log(f"limited check {asset_id} failed ({e}); keeping it")
        time.sleep(1)
    state["not_limited"], state["checked"] = sorted(not_limited), sorted(checked)
    return [a for a in owned if a not in not_limited]


def post(webhook, payload):
    if DRY_RUN:
        log("would post: " + json.dumps(payload)[:300])
        return True
    data = json.dumps(payload).encode()
    req = urllib.request.Request(webhook, data=data,
                                 headers={"Content-Type": "application/json", "User-Agent": UA})
    try:
        urllib.request.urlopen(req, timeout=20).read()
        return True
    except urllib.error.HTTPError as e:
        log(f"discord HTTP {e.code}; skipping")
    except Exception as e:
        log(f"discord failed ({e}); skipping")
    return False


def describe(side, items):
    parts = [f"{items.get(i, {}).get('name', f'Item {i}')} ({items.get(i, {}).get('value', 0):,})"
             for i in side.get("items", [])]
    if side.get("robux"):
        parts.append(f"{side['robux']:,} Robux")
    parts += [f"[{TAGS.get(t, t)}]" for t in side.get("tags", [])]
    return "\n".join(parts) or "-"


def total(side, items):
    return (sum(items.get(i, {}).get("value", 0) for i in side.get("items", []))
            + int(side.get("robux") or 0))


def main():
    webhook = os.environ.get("DISCORD_WEBHOOK_URL", "").strip()
    if DRY_RUN:
        log("dry run: nothing is posted")
    elif not webhook:
        log("DISCORD_WEBHOOK_URL secret is not set; nothing to do")
        return
    state = load_state()

    owned = owned_items()
    if owned is None:
        return
    mine = filter_limiteds(owned, state)
    log(f"owned limiteds: {len(mine)}")

    try:
        raw = get("https://api.rolimons.com/items/v2/itemdetails")["items"]
        items = {int(k): {"name": v[0], "value": v[3] if v[3] not in (None, -1) else v[2]}
                 for k, v in raw.items()}
    except Exception as e:
        log(f"item values failed ({e}); skipping this run")
        save_state(state)
        return

    ads = {}
    try:
        for row in get("https://api.rolimons.com/tradeads/v1/getrecentads").get("trade_ads", []):
            ad = parse_ad(row)
            if ad:
                ads[ad["id"]] = ad
    except Exception as e:
        log(f"recent ads failed ({e}); skipped")
    for n, asset_id in enumerate(mine):
        if n:
            time.sleep(PAGE_DELAY)
        try:
            rows = js_variable(get(f"https://www.rolimons.com/itemtrades/{asset_id}", as_json=False),
                               "trade_ads")
            if rows is None:
                log(f"item {asset_id}: no trade_ads on page; skipped")
                continue
            for row in rows:
                ad = parse_ad(row)
                if ad:
                    ads[ad["id"]] = ad
        except Exception as e:
            log(f"item {asset_id} page failed ({e}); skipped")

    mine_set, alerted = set(mine), set(state["alerted"])
    new = []
    for ad in ads.values():
        wanted = [i for i in ad["request"].get("items", []) if i in mine_set]
        if not wanted or ad["id"] in alerted:
            continue
        request_total = total(ad["request"], items)
        if request_total <= 0:
            continue
        offer_total = total(ad["offer"], items)
        ad.update(wanted=wanted, offer_total=offer_total, request_total=request_total,
                  overpay=(offer_total - request_total) / request_total * 100)
        new.append(ad)
    new.sort(key=lambda a: a["ts"])
    state["alerted"] += [a["id"] for a in new]
    log(f"ads read: {len(ads)}, new matches: {len(new)}")

    if DRY_RUN:
        state["seeded"] = True   # show what a normal run would post
    if not state.get("seeded"):
        state["seeded"] = True
        save_state(state)
        log("first run: remembered current ads without posting")
        return
    save_state(state)  # saved before posting so a crash can never cause repeat pings

    for ad in new[:MAX_POSTS]:
        wanted = ", ".join(items.get(i, {}).get("name", f"Item {i}") for i in ad["wanted"])
        embed = {
            "title": f"{ad['username']} wants your {wanted}"[:256],
            "url": f"https://www.rolimons.com/player/{ad['user_id']}",
            "color": 0x7FB77E if ad["overpay"] >= 0 else 0xC97B7B,
            "fields": [
                {"name": "They offer", "value": describe(ad["offer"], items)[:1024], "inline": False},
                {"name": "They want", "value": describe(ad["request"], items)[:1024], "inline": False},
                {"name": "Offer value", "value": f"{ad['offer_total']:,}", "inline": True},
                {"name": "Your items", "value": f"{ad['request_total']:,}", "inline": True},
                {"name": "Overpay", "value": f"{ad['overpay']:+.0f}%", "inline": True},
            ],
            "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(ad["ts"])),
        }
        post(webhook, {"username": "Roli ad alerts", "embeds": [embed]})
        time.sleep(1)
    if len(new) > MAX_POSTS:
        post(webhook, {"username": "Roli ad alerts",
                       "content": f"+{len(new) - MAX_POSTS} more new ads want your items."})


if __name__ == "__main__":
    try:
        main()
    except Exception as e:  # never fail the workflow noisily
        log(f"unexpected error ({e}); skipped")
