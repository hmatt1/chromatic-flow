#!/usr/bin/env python3
"""Once, on your own computer: gets this repo ready to send builds to TestFlight.

    pip install pyjwt cryptography
    python tools/ios/setup-signing.py

It asks for your App Store Connect API key (the file AuthKey_XXXXXXXXXX.p8, with the role Admin)
and the Issuer ID (App Store Connect, Users and Access, Integrations). Then it
  1. registers the bundle id, if Apple doesn't know it yet,
  2. uses the Apple Distribution certificate you already have, from another project's .signing folder,
  3. creates the App Store profile for this app, replacing one of the same name,
  4. puts everything into the secrets of this repo with gh. Nothing is printed or written to a file.
What it can't do: create the app itself. Apple only allows that on their site; see the end."""
import argparse
import getpass
import json
import re
import subprocess
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

import jwt
from cryptography import x509

ROOT = Path(__file__).resolve().parents[2]
BUNDLE_ID, APP_NAME, PROFILE = "com.hmatt1.chromaticflow", "Chromatic Flow", "Chromatic Flow App Store"
API = "https://api.appstoreconnect.apple.com/v1"
token = None


def api(method, path, body=None):
    request = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None)
    request.add_header("Authorization", f"Bearer {token}")
    request.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(request) as answer:
            raw = answer.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        raise SystemExit(f"Apple said no to {method} {path}: {e.code}\n{e.read().decode(errors='replace')}")


def find(path, **filters):
    query = urllib.parse.urlencode({f"filter[{k}]": v for k, v in filters.items()} | {"limit": 200})
    return api("GET", f"{path}?{query}")["data"]


def secret(name, value):
    subprocess.run(["gh", "secret", "set", name], input=value.strip().encode(), check=True, cwd=ROOT, stdout=subprocess.DEVNULL)
    print(f"  {name}")


def main():
    global token
    args = argparse.ArgumentParser()
    args.add_argument("--key", help="path of AuthKey_XXXXXXXXXX.p8")
    args.add_argument("--issuer", help="Issuer ID")
    args.add_argument("--signing", default=str(ROOT.parent / "hello-world-ios-widget" / ".signing"),
                      help="folder with distribution.p12, its password and distribution.cer")
    args = args.parse_args()

    key_path = Path((args.key or input("Path of AuthKey_XXXXXXXXXX.p8: ")).strip().strip('"'))
    issuer = (args.issuer or getpass.getpass("Issuer ID (stays hidden): ")).strip()
    name = re.fullmatch(r"AuthKey_(\w+)\.p8", key_path.name)
    key_id = name.group(1) if name else input("Key ID: ").strip()
    key = key_path.read_text()
    now = int(time.time())
    token = jwt.encode({"iss": issuer, "iat": now, "exp": now + 1000, "aud": "appstoreconnect-v1"}, key,
                       algorithm="ES256", headers={"kid": key_id, "typ": "JWT"})

    signing = Path(args.signing)
    serial = x509.load_der_x509_certificate((signing / "distribution.cer").read_bytes()).serial_number
    certificate = next((c for c in find("/certificates") if int(c["attributes"]["serialNumber"], 16) == serial), None)
    if not certificate:
        raise SystemExit(f"Apple doesn't know the certificate in {signing} any more. Give the folder of the current one with --signing.")
    print(f"Certificate: {certificate['attributes']['name']}, until {certificate['attributes']['expirationDate'][:10]}")

    bundle = next((b for b in find("/bundleIds", identifier=BUNDLE_ID) if b["attributes"]["identifier"] == BUNDLE_ID), None)
    if not bundle:
        bundle = api("POST", "/bundleIds", {"data": {"type": "bundleIds",
            "attributes": {"identifier": BUNDLE_ID, "name": APP_NAME, "platform": "IOS"}}})["data"]
    print(f"Bundle id: {BUNDLE_ID}")

    for old in find("/profiles", name=PROFILE):
        if old["attributes"]["name"] == PROFILE:
            api("DELETE", f"/profiles/{old['id']}")
    profile = api("POST", "/profiles", {"data": {"type": "profiles",
        "attributes": {"name": PROFILE, "profileType": "IOS_APP_STORE"},
        "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bundle["id"]}},
                          "certificates": {"data": [{"type": "certificates", "id": certificate["id"]}]}}}})["data"]
    print(f"Profile: {PROFILE}")

    print("Secrets:")
    secret("IOS_DIST_CERT_P12_BASE64", (signing / "distribution.p12.b64").read_text())
    secret("IOS_DIST_CERT_PASSWORD", (signing / "distribution.p12.password.txt").read_text())
    secret("IOS_PROFILE_APP_BASE64", profile["attributes"]["profileContent"])
    secret("APPSTORE_KEY_ID", key_id)
    secret("APPSTORE_ISSUER_ID", issuer)
    secret("APPSTORE_P8_KEY", key)

    if find("/apps", bundleId=BUNDLE_ID):
        print("\nAll done, the app exists. Next: gh workflow run ios.yml -f upload=true")
    else:
        print(f"""
One thing is left, and only you can do it: https://appstoreconnect.apple.com/apps, the plus, New App
  Platform iOS, Name {APP_NAME} (or another one if it is taken), any language,
  Bundle ID {BUNDLE_ID}, SKU chromaticflow
Then: gh workflow run ios.yml -f upload=true""")


if __name__ == "__main__":
    main()