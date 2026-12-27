#!/usr/bin/env python3
"""Turns a checkout of LÖVE into the app Chromatic Flow: prepare.py <love folder>

Zips the game, and changes LÖVE's Xcode project so that its iOS app has our name, icon and settings
and carries the game inside. LÖVE runs a .love file it finds in its own app by itself.
SIGN=1 sets it up for a signed build with the profile that setup-signing.py made."""
import json
import os
import re
import shutil
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HERE = ROOT / "tools" / "ios"
BUNDLE_ID, TEAM, PROFILE = "com.hmatt1.chromaticflow", "FHMS65N3XS", "Chromatic Flow App Store"
VERSION = "1.0"
OLDEST_IOS = "15.0"          # the least that Xcode 27 can do, and that Apple takes from April 2027


def zip_game(to):
    with zipfile.ZipFile(to, "w", zipfile.ZIP_DEFLATED) as z:
        files = [ROOT / n for n in ("main.lua", "conf.lua", "version.lua", "LICENSE", "THIRD-PARTY.md")]
        files += [f for d in ("game", "assets") for f in sorted((ROOT / d).rglob("*")) if f.is_file()]
        for f in files:
            z.write(f, f.relative_to(ROOT).as_posix())


def patch(text, build, sign):
    settings = {
        "INFOPLIST_FILE": '"$(SRCROOT)/game/Info.plist"',
        "MARKETING_VERSION": VERSION,
        "CURRENT_PROJECT_VERSION": build,
        "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID,
        "PRODUCT_NAME": "ChromaticFlow",
        "TARGETED_DEVICE_FAMILY": "1",
        "DEVELOPMENT_TEAM": TEAM if sign else '""',
    }
    if sign:
        settings.update({
            "CODE_SIGN_STYLE": "Manual",
            "CODE_SIGN_IDENTITY": '"Apple Distribution"',
            '"CODE_SIGN_IDENTITY[sdk=iphoneos*]"': '"Apple Distribution"',
            "PROVISIONING_PROFILE_SPECIFIER": f'"{PROFILE}"',
        })

    found = 0

    def app(match):          # only the app: the library in the project can't have a profile
        nonlocal found
        block = match.group(0)
        if '"iOS AppIcon"' not in block:
            return block
        found += 1
        for name in list(settings) + ["PROVISIONING_PROFILE"]:
            block = re.sub(r"\n\t+" + re.escape(name) + r" = [^;]*;", "", block)
        lines = "".join(f"\n\t\t\t\t{k} = {v};" for k, v in settings.items())
        return block.replace("buildSettings = {", "buildSettings = {" + lines, 1)

    text = re.sub(r"isa = XCBuildConfiguration;.*?\n\t\t\};", app, text, flags=re.S)
    assert found >= 2, "LÖVE's project looks different now"

    phase = "C40A71C0F100000000000001"
    script = 'cp \\"$SRCROOT/game/game.love\\" \\"$SRCROOT/game/PrivacyInfo.xcprivacy\\" \\"$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/\\"\\n'
    text, n = re.subn(r"(/\* love-ios \*/ = \{\s+isa = PBXNativeTarget;.*?buildPhases = \(.*?/\* Resources \*/,)",
                      lambda m: m.group(1) + f"\n\t\t\t\t{phase} /* The game */,", text, count=1, flags=re.S)
    assert n == 1, "no build phases of love-ios"
    head = "/* Begin PBXSourcesBuildPhase section */"
    assert head in text
    return text.replace(head, f"""/* Begin PBXShellScriptBuildPhase section (the game) */
\t\t{phase} /* The game */ = {{
\t\t\tisa = PBXShellScriptBuildPhase;
\t\t\talwaysOutOfDate = 1;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\tinputPaths = (
\t\t\t);
\t\t\tname = "The game";
\t\t\toutputPaths = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t\tshellPath = /bin/sh;
\t\t\tshellScript = "{script}";
\t\t}};
/* End */

{head}""", 1)


def main():
    xcode = Path(sys.argv[1]) / "platform" / "xcode"
    game = xcode / "game"
    game.mkdir(exist_ok=True)
    zip_game(game / "game.love")
    for name in ("Info.plist", "PrivacyInfo.xcprivacy"):
        shutil.copy(HERE / name, game / name)

    icons = xcode / "Images.xcassets" / "iOS AppIcon.appiconset"
    for f in icons.iterdir():
        f.unlink()
    images = []
    for look in (None, "dark", "tinted"):          # as it is, for a dark Home Screen, and in gray for one that is tinted
        name = f"icon-{look}.png" if look else "icon.png"
        shutil.copy(HERE / name, icons / name)
        images.append({"filename": name, "idiom": "universal", "platform": "ios", "size": "1024x1024",
                       **({"appearances": [{"appearance": "luminosity", "value": look}]} if look else {})})
    (icons / "Contents.json").write_text(json.dumps({"images": images, "info": {"author": "xcode", "version": 1}}))

    build = re.search(r"build = (\d+)", (ROOT / "version.lua").read_text()).group(1)
    project = xcode / "love.xcodeproj" / "project.pbxproj"
    project.write_text(patch(project.read_text(encoding="utf-8"), build, os.environ.get("SIGN") == "1"), encoding="utf-8", newline="\n")
    changed = 0
    for project in xcode.glob("*.xcodeproj/project.pbxproj"):          # the app, and LÖVE as a library
        text, n = re.subn(r"IPHONEOS_DEPLOYMENT_TARGET = [\d.]+;", f"IPHONEOS_DEPLOYMENT_TARGET = {OLDEST_IOS};",
                          project.read_text(encoding="utf-8"))
        project.write_text(text, encoding="utf-8", newline="\n")
        changed += n > 0
    assert changed == 2, "LÖVE's projects look different now"
    print(f"Chromatic Flow {VERSION} ({build}), {'signed' if os.environ.get('SIGN') == '1' else 'not signed'}")


if __name__ == "__main__":
    main()