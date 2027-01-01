#!/usr/bin/env python3
"""Fills in the page of the app in App Store Connect, from docs/store.md and the pictures of tools/store.ps1.

    pip install pyjwt cryptography
    doppler run -p apple -c dev_personal --only-secrets APPSTORECONNECT_ISSUER_ID,APPSTORECONNECT_KEY_ID,APPSTORECONNECT_API_KEY -- \
        python tools/ios/appstore.py [--write] [--pictures <folder>]

Without --write it only says what would change. It can run as often as one likes: what is right already stays as it is.
It never sends anything to the review. What Apple only allows on their site: App Privacy, the trader status for the EU, and the contact for the review,
which isn't in this repo because everybody can read that."""
import argparse
import hashlib
import importlib.util
import json
import re
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("signing", ROOT / "tools" / "ios" / "setup-signing.py")
signing = importlib.util.module_from_spec(spec)
spec.loader.exec_module(signing)

SITE = "https://hmatt1.github.io/chromatic-flow-support/"
CATEGORIES = {"primaryCategory": "GAMES", "primarySubcategoryOne": "GAMES_PUZZLE", "primarySubcategoryTwo": "GAMES_CASUAL"}
COPYRIGHT = "2027 " + re.search(r"\(c\) \d+ (.+)", (ROOT / "LICENSE").read_text(encoding="utf-8")).group(1).strip()
# Nothing of all this is in the game. What a player builds stays on their phone, and links open in the browser, not in the app
NEVER = ["alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "gunsOrOtherWeapons", "medicalOrTreatmentInformation", "profanityOrCrudeHumor",
         "sexualContentGraphicAndNudity", "sexualContentOrNudity", "horrorOrFearThemes", "matureOrSuggestiveThemes", "violenceCartoonOrFantasy",
         "violenceRealisticProlongedGraphicOrSadistic", "violenceRealistic"]
NO = ["advertising", "gambling", "healthOrWellnessTopics", "lootBox", "messagingAndChat", "parentalControls", "ageAssurance", "socialMedia", "socialMediaAgeRestricted",
      "sharedLocation", "datingAndRelationships", "unrestrictedWebAccess", "userGeneratedContent"]
AGE = {k: "NONE" for k in NEVER} | {k: False for k in NO}
SCREEN = "APP_IPHONE_67"          # the largest iPhones, also those with 1320 x 2868. Apple makes the smaller ones out of it

write = False


def call(method, path, body=None, missing=False):
    url = path if path.startswith("http") else "https://api.appstoreconnect.apple.com" + path
    request = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body else None)
    request.add_header("Authorization", f"Bearer {signing.token}")
    request.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(request) as answer:
            raw = answer.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        if missing and e.code == 404:
            return {"data": None}
        raise SystemExit(f"Apple said no to {method} {path}: {e.code}\n{e.read().decode(errors='replace')}")


def every(path):
    out = []
    while path:
        page = call("GET", path)
        out += page["data"]
        path = page.get("links", {}).get("next")
    return out


def ref(kind, id):
    return {"data": {"type": kind, "id": id}}


def short(value):
    text = str(value).replace("\n", " ")
    return text if len(text) < 70 else text[:67] + "..."


def update(what, thing, wanted):
    """Changes only what isn't so yet"""
    new = {k: v for k, v in wanted.items() if thing["attributes"].get(k) != v}
    if not new:
        return print(f"  {what}: as it should be")
    for k, v in new.items():
        print(f"  {what}: {k} = {short(v)}")
    if write:
        call("PATCH", f"/v1/{thing['type']}/{thing['id']}", {"data": {"type": thing["type"], "id": thing["id"], "attributes": new}})


def texts():
    page = (ROOT / "docs" / "store.md").read_text(encoding="utf-8")
    return dict(re.findall(r"^## ([^\n]+)\n\n```text\n(.*?)\n```", page, re.S | re.M))


def pictures(folder, localization):
    files = sorted(folder.glob("*.png"))
    if not files:
        return print(f"  pictures: none in {folder}")
    wanted = [(f.name, hashlib.md5(f.read_bytes()).hexdigest()) for f in files]
    sets = every(f"/v1/appStoreVersionLocalizations/{localization}/appScreenshotSets?limit=50")
    mine = next((s for s in sets if s["attributes"]["screenshotDisplayType"] == SCREEN), None)
    there = every(f"/v1/appScreenshotSets/{mine['id']}/appScreenshots?limit=50") if mine else []
    if [(s["attributes"]["fileName"], s["attributes"]["sourceFileChecksum"]) for s in there] == wanted:
        return print(f"  pictures: all {len(files)} are there")
    print(f"  pictures: {len(files)} new ones instead of {len(there)}")
    if not write:
        return
    for old in there:
        call("DELETE", f"/v1/appScreenshots/{old['id']}")
    if not mine:
        mine = call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": SCREEN},
            "relationships": {"appStoreVersionLocalization": ref("appStoreVersionLocalizations", localization)}}})["data"]
    ids = []
    for file, (name, checksum) in zip(files, wanted):
        data = file.read_bytes()
        shot = call("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots", "attributes": {"fileName": name, "fileSize": len(data)},
            "relationships": {"appScreenshotSet": ref("appScreenshotSets", mine["id"])}}})["data"]
        for part in shot["attributes"]["uploadOperations"]:
            request = urllib.request.Request(part["url"], method=part["method"], data=data[part["offset"]:part["offset"] + part["length"]])
            for header in part["requestHeaders"]:
                request.add_header(header["name"], header["value"])
            urllib.request.urlopen(request).close()
        call("PATCH", f"/v1/appScreenshots/{shot['id']}", {"data": {"type": "appScreenshots", "id": shot["id"],
            "attributes": {"uploaded": True, "sourceFileChecksum": checksum}}})
        ids.append(shot["id"])
    call("PATCH", f"/v1/appScreenshotSets/{mine['id']}/relationships/appScreenshots", {"data": [{"type": "appScreenshots", "id": i} for i in ids]})
    for id in ids:
        for _ in range(60):
            state = call("GET", f"/v1/appScreenshots/{id}")["data"]["attributes"]["assetDeliveryState"]
            if state["state"] in ("COMPLETE", "FAILED"):
                break
            time.sleep(3)
        print(f"    {id}: {state['state']} {state.get('errors') or ''}")


def main():
    global write
    args = argparse.ArgumentParser()
    args.add_argument("--write", action="store_true")
    args.add_argument("--pictures", type=Path, default=ROOT.parent / "chromatic-flow-store")
    args = args.parse_args()
    write = args.write

    import os
    key_id, key = os.environ["APPSTORECONNECT_KEY_ID"].strip(), signing.private_key("APPSTORECONNECT_API_KEY")
    for individual in (True, False):
        signing.token = signing.token_for(key_id, key, individual)
        if signing.works():
            break
    else:
        raise SystemExit("Apple doesn't accept the key.")
    text = texts()

    app = call("GET", f"/v1/apps?filter[bundleId]={signing.BUNDLE_ID}")["data"][0]
    version = next(v for v in every(f"/v1/apps/{app['id']}/appStoreVersions") if v["attributes"]["appVersionState"] in
                   ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"))
    info = next(i for i in every(f"/v1/apps/{app['id']}/appInfos") if i["attributes"]["state"] not in ("READY_FOR_DISTRIBUTION", "REPLACED_WITH_NEW_INFO"))
    print(f"{app['attributes']['name']}, version {version['attributes']['versionString']}" + ("" if write else ". Nothing is written, only said"))

    # The fonts, icons and libraries are by others, and their licenses allow this
    update("app", app, {"contentRightsDeclaration": "USES_THIRD_PARTY_CONTENT"})
    update("version", version, {"copyright": COPYRIGHT, "releaseType": "MANUAL"})
    for l in every(f"/v1/appInfos/{info['id']}/appInfoLocalizations"):
        update(l["attributes"]["locale"], l, {"name": text["Name"], "subtitle": text["Subtitle"], "privacyPolicyUrl": SITE + "privacy.html"})
    update("age rating", call("GET", f"/v1/appInfos/{info['id']}/ageRatingDeclaration")["data"], AGE)

    now = {k: (call("GET", f"/v1/appInfos/{info['id']}/{k}", missing=True)["data"] or {}).get("id") for k in CATEGORIES}
    if now == CATEGORIES:
        print("  categories: as they should be")
    else:
        print("  categories: " + ", ".join(CATEGORIES.values()))
        if write:
            call("PATCH", f"/v1/appInfos/{info['id']}", {"data": {"type": "appInfos", "id": info["id"],
                "relationships": {k: ref("appCategories", v) for k, v in CATEGORIES.items()}}})

    for l in every(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations"):
        update(l["attributes"]["locale"], l, {"description": text["Description"], "keywords": text["Keywords"], "promotionalText": text["Promotional text"], "supportUrl": SITE})
        pictures(args.pictures, l["id"])

    review = call("GET", f"/v1/appStoreVersions/{version['id']}/appStoreReviewDetail", missing=True)["data"]
    wanted = {"notes": text["Review notes"], "demoAccountRequired": False}
    if review:
        update("review", review, wanted)
    else:
        print("  review: the notes, without a contact")
        if write:
            call("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": wanted,
                "relationships": {"appStoreVersion": ref("appStoreVersions", version["id"])}}})

    newest = call("GET", f"/v1/builds?filter[app]={app['id']}&filter[processingState]=VALID&filter[expired]=false&sort=-uploadedDate&limit=1")["data"][0]
    chosen = call("GET", f"/v1/appStoreVersions/{version['id']}/build", missing=True)["data"]
    if chosen and chosen["id"] == newest["id"]:
        print(f"  build: {newest['attributes']['version']}, the newest")
    else:
        print(f"  build: {newest['attributes']['version']}")
        if write:
            call("PATCH", f"/v1/appStoreVersions/{version['id']}/relationships/build", ref("builds", newest["id"]))

    # Free, everywhere
    prices = call("GET", f"/v1/appPriceSchedules/{app['id']}/manualPrices?include=appPricePoint&limit=5", missing=True)
    paid = [p["attributes"]["customerPrice"] for p in prices.get("included", []) if p["type"] == "appPricePoints"]
    if paid and all(float(p) == 0 for p in paid):
        print("  price: free")
    else:
        print(f"  price: free, now {paid or 'none'}")
        if write:
            free = next(p for p in every(f"/v1/apps/{app['id']}/appPricePoints?filter[territory]=USA&limit=200") if float(p["attributes"]["customerPrice"]) == 0)
            call("POST", "/v1/appPriceSchedules", {"data": {"type": "appPriceSchedules", "relationships": {"app": ref("apps", app["id"]),
                "baseTerritory": ref("territories", "USA"), "manualPrices": {"data": [{"type": "appPrices", "id": "${free}"}]}}},
                "included": [{"type": "appPrices", "id": "${free}", "attributes": {"startDate": None}, "relationships": {"appPricePoint": ref("appPricePoints", free["id"])}}]})
    territories = [t["id"] for t in every("/v1/territories?limit=200")]
    there = call("GET", f"/v1/apps/{app['id']}/appAvailabilityV2", missing=True)["data"]
    if there:
        on = every(f"/v2/appAvailabilities/{there['id']}/territoryAvailabilities?limit=200")
        off = [t for t in on if not t["attributes"]["available"]]
        print(f"  regions: {len(on) - len(off)} of {len(territories)}" + (", and new ones" if there["attributes"]["availableInNewTerritories"] else ""))
        for t in off:
            update("region", t, {"available": True})
    else:
        print(f"  regions: all {len(territories)}, and new ones")
        if write:
            call("POST", "/v2/appAvailabilities", {"data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True},
                "relationships": {"app": ref("apps", app["id"]), "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": f"${{{t}}}"} for t in territories]}}},
                "included": [{"type": "territoryAvailabilities", "id": f"${{{t}}}", "attributes": {"available": True},
                              "relationships": {"territory": ref("territories", t)}} for t in territories]})


if __name__ == "__main__":
    main()