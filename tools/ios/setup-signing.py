#!/usr/bin/env python3
"""Once, on your own computer: gets this repo ready to send builds to TestFlight.

    pip install pyjwt cryptography
    doppler run -p apple -c dev_personal -- python tools/ios/setup-signing.py

It needs two App Store Connect API keys, from the environment, here filled by Doppler:
    APPSTORECONNECT_ISSUER_ID
    APPSTORECONNECT_ADMIN_KEY_ID, APPSTORECONNECT_ADMIN_API_KEY   role Admin, only used here
    APPSTORECONNECT_KEY_ID, APPSTORECONNECT_API_KEY               for uploads, goes to GitHub;
                                                                  may be an individual key
Then it
  1. registers the bundle id, if Apple doesn't know it yet,
  2. uses the Apple Distribution certificate you already have, from another project's .signing folder,
  3. creates the App Store profile for this app, replacing one of the same name,
  4. puts everything into the secrets of this repo with gh. No secret is printed or written to a file.
What it can't do: create the app itself. Apple only allows that on their site; see the end."""
import argparse
import base64
import json
import os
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


def private_key(name):
    """The text of a .p8 file, also if it was stored in one line or as base64"""
    key = os.environ[name].strip().strip('"').replace("\\n", "\n")
    if "BEGIN" not in key:
        try:
            key = base64.b64decode(key).decode()
        except ValueError:
            pass
        if "BEGIN" not in key:          # only what is between the first and the last line
            key = "-----BEGIN PRIVATE KEY-----\n" + os.environ[name].strip() + "\n-----END PRIVATE KEY-----"
    head, body, tail = "-----BEGIN PRIVATE KEY-----", key.split("KEY-----")[1].split("-----END")[0], "-----END PRIVATE KEY-----"
    body = "".join(body.split())
    return "\n".join([head] + [body[i:i + 64] for i in range(0, len(body), 64)] + [tail]) + "\n"


def token_for(key_id, key, individual=False):
    now = int(time.time())
    who = {"sub": "user"} if individual else {"iss": os.environ["APPSTORECONNECT_ISSUER_ID"].strip()}
    return jwt.encode(who | {"iat": now, "exp": now + 1000, "aud": "appstoreconnect-v1"}, key,
                      algorithm="ES256", headers={"kid": key_id, "typ": "JWT"})


def works():
    request = urllib.request.Request(API + "/apps", headers={"Authorization": f"Bearer {token}"})
    try:
        return urllib.request.urlopen(request).status == 200
    except urllib.error.HTTPError:
        return False


def find(path, **filters):
    query = urllib.parse.urlencode({f"filter[{k}]": v for k, v in filters.items()} | {"limit": 200})
    return api("GET", f"{path}?{query}")["data"]


def secret(name, value):
    subprocess.run(["gh", "secret", "set", name], input=value.strip().encode(), check=True, cwd=ROOT, stdout=subprocess.DEVNULL)
    print(f"  {name}")


def main():
    global token
    args = argparse.ArgumentParser()
    args.add_argument("--signing", default=str(ROOT.parent / "hello-world-ios-widget" / ".signing"),
                      help="folder with distribution.p12, its password and distribution.cer")
    args = args.parse_args()

    missing = [n for n in ("ISSUER_ID", "ADMIN_KEY_ID", "ADMIN_API_KEY", "KEY_ID", "API_KEY") if not os.environ.get("APPSTORECONNECT_" + n)]
    if missing:
        raise SystemExit("Missing: " + ", ".join("APPSTORECONNECT_" + n for n in missing) + ". See the top of this file.")
    upload_id, upload_key = os.environ["APPSTORECONNECT_KEY_ID"].strip(), private_key("APPSTORECONNECT_API_KEY")
    individual = None
    for kind in (False, True):          # the key of a person signs in in another way than that of a team
        token = token_for(upload_id, upload_key, kind)
        if individual is None and works():
            individual = kind
    if individual is None:
        raise SystemExit("Apple doesn't accept the key for uploads (APPSTORECONNECT_KEY_ID, APPSTORECONNECT_API_KEY).")
    token = token_for(os.environ["APPSTORECONNECT_ADMIN_KEY_ID"].strip(), private_key("APPSTORECONNECT_ADMIN_API_KEY"))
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
    secret("APPSTORE_KEY_ID", upload_id)
    secret("APPSTORE_ISSUER_ID", os.environ["APPSTORECONNECT_ISSUER_ID"])
    # Apple's tool for uploads tells the two apart by the name of the key's file
    subprocess.run(["gh", "variable", "set", "APPSTORE_KEY_FILE", "--body", "ApiKey" if individual else "AuthKey"], check=True, cwd=ROOT)
    secret("APPSTORE_P8_KEY", upload_key)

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