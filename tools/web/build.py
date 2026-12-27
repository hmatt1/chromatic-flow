#!/usr/bin/env python3
"""Chromatic Flow as a web page: build.py <folder for the page>

The first time it builds LÖVE 12 for the browser, from the same commit as tools/build-love.ps1, with love.patch
and Emscripten. That takes some minutes and 3 GB in the folder "love-web" next to this repository ($LOVE_WEB for
another one). After that it only packs the game. Needs git, CMake, Ninja, and Python with Pillow.
  python tools/web/build.py page && python -m http.server -d page"""
import gzip
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
HERE = ROOT / "tools" / "web"
WORK = Path(os.environ.get("LOVE_WEB") or ROOT.parent / "love-web").resolve()

SOURCES = {          # LÖVE and its libraries as in tools/build-love.ps1
    "love": ("https://github.com/love2d/love.git", "cd273035e9b06cc3d5e2e73a3df0deaada25443d"),
    "megasource": ("https://github.com/love2d/megasource.git", "14937cda16712142223af85301d261153a35719b"),
    "emsdk": ("https://github.com/emscripten-core/emsdk.git", "8a318c8b9a41a21936328f0fdff3498d46b7b518"),
}
EMSCRIPTEN = "7.0.5"


def run(*command, **options):
    subprocess.run([str(c) for c in command], check=True, **options)


def fetch(name):
    url, commit = SOURCES[name]
    folder = WORK / name
    if not (folder / ".git").exists():
        run("git", "init", "-q", folder)
        run("git", "-C", folder, "config", "core.autocrlf", "false")
        run("git", "-C", folder, "remote", "add", "origin", url)
    run("git", "-C", folder, "fetch", "-q", "--depth", "1", "origin", commit)
    run("git", "-C", folder, "checkout", "-q", "-f", "FETCH_HEAD")
    return folder


def cmake():
    """On Windows the one of Visual Studio, as in build-love.ps1"""
    where = Path(os.environ.get("ProgramFiles(x86)", "")) / "Microsoft Visual Studio/Installer/vswhere.exe"
    if where.is_file():
        studio = subprocess.run([where, "-latest", "-property", "installationPath"], capture_output=True, text=True).stdout.strip()
        its = Path(studio) / "Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"
        if studio and its.is_file():
            return its
    return "cmake"


def engine():
    """The folder with love.js, love.wasm and the licenses of all that is in them"""
    made_from = repr((SOURCES, EMSCRIPTEN)).encode() + b"".join((HERE / n).read_bytes() for n in ("CMakeLists.txt", "love.patch"))
    mark, done = hashlib.sha256(made_from).hexdigest(), WORK / "engine"
    if (done / "made-from").is_file() and (done / "made-from").read_text() == mark:
        return done
    WORK.mkdir(parents=True, exist_ok=True)
    love, mega, emsdk = (fetch(n) for n in ("love", "megasource", "emsdk"))
    run("git", "-C", love, "apply", HERE / "love.patch")
    for command in ("install", "activate"):
        run(sys.executable, emsdk / "emsdk.py", command, EMSCRIPTEN)
    emscripten = emsdk / "upstream" / "emscripten"
    environment = {**os.environ, "EMSDK": str(emsdk), "EM_CONFIG": str(emsdk / ".emscripten")}
    build = WORK / "build"
    shutil.rmtree(build, ignore_errors=True)
    run(cmake(), "-S", HERE, "-B", build, "-G", "Ninja", "-Wno-dev", "-DCMAKE_BUILD_TYPE=MinSizeRel",
        f"-DCMAKE_TOOLCHAIN_FILE={(emscripten / 'cmake/Modules/Platform/Emscripten.cmake').as_posix()}",
        f"-DMEGA={mega.as_posix()}", f"-DLOVE={love.as_posix()}", env=environment)
    run(cmake(), "--build", build, "--target", "love", env=environment)

    shutil.rmtree(done, ignore_errors=True)
    done.mkdir()
    for name in ("love.js", "love.wasm"):
        shutil.copy(build / "love" / name, done / name)
    libraries = mega / "libs"
    licenses = [("LÖVE, changed for the browser, and the libraries it brings along", love / "license.txt"),
                ("SDL", libraries / "SDL3/LICENSE.txt"), ("FreeType", libraries / "freetype/docs/FTL.TXT"),
                ("HarfBuzz", libraries / "harfbuzz/COPYING"), ("Lua", libraries / "lua-5.1.5/COPYRIGHT"),
                ("zlib", libraries / "zlib-1.3.1/LICENSE"), ("libogg", libraries / "libogg-1.3.2/COPYING"),
                ("libvorbis", libraries / "libvorbis-1.3.5/COPYING"), ("Emscripten", emscripten / "LICENSE")]
    (done / "licenses.txt").write_text(
        "".join(f"{'=' * 78}\n{name}\n{'=' * 78}\n\n{file.read_text(encoding='utf-8', errors='replace').strip()}\n\n\n" for name, file in licenses),
        encoding="utf-8", newline="\n")
    (done / "made-from").write_text(mark)
    return done


def zip_game(to):
    """Always the same bytes for the same files, or a new page would make everybody load it again"""
    files = [ROOT / n for n in ("main.lua", "conf.lua", "version.lua")]
    files += sorted((ROOT / "game").glob("*.lua")) + sorted((ROOT / "assets").glob("*.ttf"))
    with zipfile.ZipFile(to, "w") as z:
        for f in files:
            if f.suffix == ".lua" and re.search(rb"\\x[0-9a-fA-F]{2}", f.read_bytes()):
                sys.exit(f"{f}: \\x.. in a string is only for LuaJIT, and a browser has plain Lua 5.1. Write \\ddd")
            z.writestr(zipfile.ZipInfo(f.relative_to(ROOT).as_posix()), f.read_bytes(), zipfile.ZIP_DEFLATED, 9)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    made, page = engine(), Path(sys.argv[1]).resolve()
    if page.exists() and any(page.iterdir()) and not (page / "manifest.webmanifest").exists():
        sys.exit(f"There is something else in {page}")
    shutil.rmtree(page, ignore_errors=True)
    page.mkdir(parents=True)

    zip_game(page / "game.love")
    for name in ("love.js", "love.wasm"):
        shutil.copy(made / name, page / name)
    names, size = {}, 0
    for name in ("love.js", "love.wasm", "game.love"):
        data = (page / name).read_bytes()
        stem, end = name.split(".")
        names[name] = f"{stem}-{hashlib.sha256(data).hexdigest()[:10]}.{end}"
        (page / name).rename(page / names[name])
        size += len(data) if name != "love.js" else 0
        print(f"{names[name]:28}{len(data) / 1024:8.0f} KB, {len(gzip.compress(data)) / 1024:6.0f} KB as it is sent")

    icon = Image.open(ROOT / "tools" / "ios" / "icon.png").convert("RGB")
    for n in (64, 180, 192, 512):
        icon.resize((n, n), Image.LANCZOS).save(page / f"icon-{n}.png", optimize=True)
    icons = [{"src": f"icon-{n}.png", "sizes": f"{n}x{n}", "type": "image/png"} for n in (192, 512)]
    (page / "manifest.webmanifest").write_text(json.dumps({
        "name": "Chromatic Flow", "short_name": "Chromatic Flow", "start_url": "./", "scope": "./",
        "display": "standalone", "orientation": "portrait", "background_color": "#06070d", "theme_color": "#06070d",
        "icons": icons + [{**icons[1], "purpose": "maskable"}]}, indent=1))

    third = (ROOT / "THIRD-PARTY.md").read_text(encoding="utf-8")
    fonts = "".join(f"\n\n{f.name}\n\n{f.read_text(encoding='utf-8')}" for f in sorted((ROOT / "assets").glob("*.txt")))
    (page / "LICENSES.txt").write_text(
        f"Chromatic Flow\n\n{(ROOT / 'LICENSE').read_text(encoding='utf-8')}\n\n{third}{fonts}\n\n\n{(made / 'licenses.txt').read_text(encoding='utf-8')}",
        encoding="utf-8", newline="\n")

    def fill(name, values):
        text = (HERE / name).read_text(encoding="utf-8")
        text = re.sub(r"\{\{(.+?)\}\}", lambda m: values[m.group(1)], text)
        (page / name).write_text(text, encoding="utf-8", newline="\n")
        return text

    text = fill("index.html", {**names, "bytes": str(size)})
    files = ["./", *names.values(), "manifest.webmanifest", "icon-64.png", "icon-192.png"]
    fill("sw.js", {"files": json.dumps(files), "version": hashlib.sha256(text.encode()).hexdigest()[:10]})
    print(f"The page is in {page}")


if __name__ == "__main__":
    main()
