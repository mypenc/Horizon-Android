#!/usr/bin/env python3
"""Publish the third-party libraries the web exporters need, for the Pages site.

Browsers cannot fetch libraries.minecraft.net (no CORS headers). This runs in CI: it downloads the
pinned 26.3 version JSON, checks it against research-lock.json, then downloads every Linux library
that is NOT in the com.mojang group (those come out of the server bundle in the browser) and
verifies each jar's sha1 before writing it. No Mojang game files, no assets: open-source jars only.

usage: web_libs.py OUT_DIR
"""
import hashlib, json, os, sys, urllib.request

LOCK = json.load(open(os.path.join(os.path.dirname(__file__), "..", "research-lock.json")))["minecraft"]
MANIFEST = f"https://piston-meta.mojang.com/v1/packages/{LOCK['manifest_sha1']}/{LOCK['version']}.json"


def fetch(url):
    with urllib.request.urlopen(url, timeout=120) as r:
        return r.read()


def allowed(lib):
    rules = lib.get("rules")
    if not rules:
        return True
    ok = False
    for r in rules:
        os_ = r.get("os")
        if os_ and os_.get("name") not in (None, "linux"):
            continue
        if os_ and os_.get("arch") not in (None, "x86_64", "x86"):
            continue
        ok = r.get("action") == "allow"
    return ok


def main(out):
    raw = fetch(MANIFEST)
    got = hashlib.sha1(raw).hexdigest()
    if got != LOCK["manifest_sha1"] and got not in LOCK.get("accepted_manifest_sha1", []):
        sys.exit(f"version json sha1 {got} is not pinned")
    manifest = json.loads(raw)
    entries, seen = [], set()
    for lib in manifest["libraries"]:
        art = (lib.get("downloads") or {}).get("artifact")
        name = lib["name"]
        if not art or not allowed(lib) or name.startswith("com.mojang:"):
            continue
        if "natives" in name or "native" in name.split(":")[-1]:
            continue
        if art["path"] in seen:
            continue
        seen.add(art["path"])
        data = fetch(art["url"])
        if hashlib.sha1(data).hexdigest() != art["sha1"]:
            sys.exit(f"sha1 mismatch for {name}")
        dest = os.path.join(out, art["path"])
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        open(dest, "wb").write(data)
        entries.append({"name": name, "path": art["path"], "sha1": art["sha1"], "size": art["size"]})
        print("ok", name, art["size"])
    json.dump({"version": LOCK["version"], "libraries": entries}, open(os.path.join(out, "index.json"), "w"), indent=1)
    print(len(entries), "libraries,", sum(e["size"] for e in entries) // 1024, "KiB")


if __name__ == "__main__":
    main(sys.argv[1])
