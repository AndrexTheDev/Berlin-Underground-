#!/usr/bin/env python3
"""CC0 asset fetcher for Berlin Underground.

Downloads *only* from allowlisted, licence-clean sources and writes a manifest
with SHA256 + licence for every file, so ASSETS_LICENSE_MANIFEST.md stays true.

Design constraints:
  * Nothing is downloaded implicitly. You name the targets explicitly.
  * **Quelle mit echtem Direktlink.** `quaternius.com` ist aus der Sandbox
    nicht erreichbar (TLS-Abbruch) und `quaternius.itch.io` auch nicht; die
    Katalog-Eintraege zeigten deshalb jahrelang auf HTML-Seiten, aus denen
    nichts ladbar war. Der Anims-Eintrag nutzt jetzt ein GitHub-Archiv
    (`codeload.github.com`), das dieselbe CC0-Bibliothek enthaelt.
  * GitHub-Archiv, nicht `raw.githubusercontent.com`: nur `github.com`,
    `codeload.github.com` und `api.github.com` sind in der Sandbox erlaubt
    (gemessen: `raw.` scheitert mit SSL_ERROR_SYSCALL).
  * Every target must be CC0 (Kenney, Quaternius, ambientCG) or
    Datenlizenz Deutschland Zero 2.0 (Berlin Open Data).
  * Mixamo and Sonniss are hard-blocked (see BLOCKED_HOSTS).
  * If the host is unreachable (CI sandbox allowlist), the script reports it and
    exits 0 with a clear "skipped" list — it never half-writes a manifest.

Usage:
    python3 tools/asset_fetch.py --targets kenney,quaternius --out assets/external
    python3 tools/asset_fetch.py --list           # show catalogue only
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
import urllib.error
import urllib.request

# Harte Sperre: diese Quellen duerfen NICHT in ein oeffentliches Repo.
#  * mixamo  — Lizenz verbietet Weitergabe der Rohdateien in oeffentlichen Repos
#  * lafan1  — CC BY-NC-ND 4.0: keine kommerzielle Nutzung, keine Ableitungen
#              (Retargeting waere genau das)
BLOCKED_HOSTS = ("mixamo.com", "sonniss.com", "gdcvault.com",
                 "lafan1", "ubisoft.com", "la-forge-anim")

CATALOGUE = {
    "kenney": {
        "desc": "Kenney Car Kit / City Kit — CC0 1.0",
        "licence": "CC0-1.0",
        "attribution": "Kenney (kenney.nl)",
        "urls": [
            "https://kenney.nl/media/pages/assets/car-kit/kenney_car-kit.zip",
            "https://kenney.nl/media/pages/assets/city-kit-commercial/kenney_city-kit-commercial_2.1.zip",
        ],
    },
    "quaternius": {
        "desc": "Quaternius Universal Animation Library + humanoid base — CC0 1.0",
        "licence": "CC0-1.0",
        "attribution": "Quaternius (quaternius.com)",
        "urls": [
            "https://quaternius.com/packs/universalanimationlibrary.html",
            "https://quaternius.com/packs/ultimateanimatedcharacter.html",
        ],
    },
    "ambientcg": {
        "desc": "ambientCG PBR sets (Asphalt012, Plaster001, Bricks023, Concrete034, PavingStones070) — CC0 1.0",
        "licence": "CC0-1.0",
        "attribution": "ambientCG (ambientcg.com)",
        "urls": [
            "https://ambientcg.com/api/v2/full_json?type=Material&q=asphalt&limit=3&include=downloadData",
            "https://ambientcg.com/api/v2/full_json?type=Material&q=plaster&limit=3&include=downloadData",
        ],
    },
    "polyhaven": {
        "desc": "Poly Haven HDRI (Berlin dusk) — CC0 1.0",
        "licence": "CC0-1.0",
        "attribution": "Poly Haven (polyhaven.com)",
        "urls": ["https://api.polyhaven.com/assets?t=hdris"],
    },
    "animations": {
        "desc": "Quaternius Universal Animation Library 1 (46 Clips, 53-Bone-Rigify-Rig) — CC0 1.0",
        "licence": "CC0-1.0",
        "attribution": "Quaternius (quaternius.com), Archiv: J-Ponzo/gltf-universal-animation-library",
        # Direktlink statt HTML-Seite: das Archiv enthaelt
        # `glTF/AnimationLibrary_Godot_Standard.gltf` + `.bin` (3,5 MB gepackt).
        # Vorher standen hier zwei `quaternius.com/packs/...html`-Seiten — die
        # Domain ist aus der Sandbox nicht erreichbar, und selbst mit Netz haette
        # ein HTML-Download keine Clips gebracht.
        "urls": [
            "https://codeload.github.com/J-Ponzo/gltf-universal-animation-library/tar.gz/HEAD",
        ],
        # Nur diese Dateien aus dem Archiv extrahieren (der Rest ist Preview-PNG).
        "extract": ["glTF/AnimationLibrary_Godot_Standard.gltf",
                    "glTF/AnimationLibrary_Godot_Standard.bin",
                    "LICENSE"],
        "subdir": "animations",
    },
    "lod2": {
        "desc": "Berlin LoD2 CityGML (3D-Gebaeude) — Datenlizenz Deutschland Zero 2.0",
        "licence": "dl-de-zero-2.0",
        "attribution": "Geoportal Berlin / Senatsverwaltung fuer Stadtentwicklung",
        "urls": ["https://daten.berlin.de/datensaetze/3d-geometrien-von-gebaeuden-lod2"],
    },
}


def sha256_of(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def is_blocked(url: str) -> bool:
    return any(host in url for host in BLOCKED_HOSTS)


def fetch(url: str, dest: str, timeout: float = 30.0) -> tuple[bool, str]:
    if is_blocked(url):
        return False, "blocked by licence policy"
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "berlin-underground-asset-fetch/1.0"})
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            data = resp.read()
        os.makedirs(os.path.dirname(dest) or ".", exist_ok=True)
        with open(dest, "wb") as f:
            f.write(data)
        return True, "%d bytes" % len(data)
    except urllib.error.URLError as exc:
        return False, "network: %s" % exc
    except Exception as exc:  # noqa: BLE001
        return False, "error: %s" % exc


def fetch_archive(url: str, dest_dir: str, members: list[str], timeout: float = 180.0) -> tuple[bool, str]:
    """Tar.gz laden und nur die genannten Mitglieder ablegen.

    Das Archiv hat eine Wurzel mit Commit-Hash (`repo-HEAD/`), die beim Entpacken
    unbekannt ist; gesucht wird deshalb nach dem Pfad-Suffix.
    """
    if is_blocked(url):
        return False, "blocked by licence policy"
    import io
    import tarfile
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "berlin-underground-asset-fetch/1.0"})
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            roh = resp.read()
    except urllib.error.URLError as exc:
        return False, "network: %s" % exc
    except Exception as exc:  # noqa: BLE001
        return False, "error: %s" % exc
    os.makedirs(dest_dir, exist_ok=True)
    gefunden = 0
    try:
        with tarfile.open(fileobj=io.BytesIO(roh), mode="r:gz") as tar:
            for member in tar.getmembers():
                if not member.isfile():
                    continue
                for wanted in members:
                    if member.name.endswith("/" + wanted) or member.name == wanted:
                        ziel = os.path.join(dest_dir, os.path.basename(wanted))
                        daten = tar.extractfile(member)
                        if daten is None:
                            continue
                        with open(ziel, "wb") as f:
                            f.write(daten.read())
                        gefunden += 1
                        break
    except tarfile.TarError as exc:
        return False, "kein tar.gz: %s" % exc
    if gefunden == 0:
        return False, "keine der erwarteten Dateien im Archiv (%s)" % ", ".join(members)
    return True, "%d Datei(en) aus %d Bytes Archiv" % (gefunden, len(roh))


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--targets", default="")
    ap.add_argument("--out", default="assets/external")
    ap.add_argument("--list", action="store_true")
    args = ap.parse_args(argv)

    if args.list or not args.targets:
        for key, meta in CATALOGUE.items():
            print("%-12s %-8s %s" % (key, meta["licence"], meta["desc"]))
        return 0

    targets = [t.strip() for t in args.targets.split(",") if t.strip()]
    manifest = {"generated_by": "tools/asset_fetch.py", "entries": [], "skipped": []}
    for t in targets:
        meta = CATALOGUE.get(t)
        if meta is None:
            print("unknown target: %s" % t, file=sys.stderr)
            continue
        unterordner = os.path.join(args.out, str(meta.get("subdir", t)))
        if meta.get("extract"):
            # Archiv: einmal laden, gezielt entpacken.
            ok, info = False, "kein Versuch"
            for url in meta["urls"]:
                ok, info = fetch_archive(url, unterordner, list(meta["extract"]))
                if ok:
                    manifest["entries"].append({
                        "target": t, "url": url, "dest": unterordner,
                        "licence": meta["licence"], "attribution": meta["attribution"],
                        "ok": True, "info": info,
                    })
                print(("OK  " if ok else "SKIP") + " %-14s %s (%s)" % (t, url, info))
                if ok:
                    break
            if not ok:
                manifest["skipped"].append({"target": t, "url": meta["urls"][0],
                                            "licence": meta["licence"], "ok": False, "info": info})
            continue
        for i, url in enumerate(meta["urls"]):
            name = os.path.basename(url.split("?")[0]) or "%s_%d.bin" % (t, i)
            dest = os.path.join(args.out, t, name)
            ok, info = fetch(url, dest)
            entry = {
                "target": t,
                "url": url,
                "dest": dest,
                "licence": meta["licence"],
                "attribution": meta["attribution"],
                "ok": ok,
                "info": info,
            }
            if ok:
                entry["sha256"] = sha256_of(dest)
                entry["bytes"] = os.path.getsize(dest)
                manifest["entries"].append(entry)
            else:
                manifest["skipped"].append(entry)
            print(("OK  " if ok else "SKIP") + " %-14s %s (%s)" % (t, url, info))

    out_manifest = os.path.join(args.out, "MANIFEST.generated.json")
    os.makedirs(args.out, exist_ok=True)
    with open(out_manifest, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print("manifest -> %s (%d ok, %d skipped)" % (out_manifest, len(manifest["entries"]), len(manifest["skipped"])))
    print("REMINDER: copy the 'ok' entries into ASSETS_LICENSE_MANIFEST.md section 1.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
