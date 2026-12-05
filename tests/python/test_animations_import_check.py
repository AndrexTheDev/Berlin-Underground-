#!/usr/bin/env python3
"""Tests fuer tools/animations_import_check.py.

Der Pruefer ist die Instanz, die falsche Clip-Namen findet, bevor sie im Spiel
als "Figur steht still" auffallen. Wenn er selbst falsch liegt, ist die ganze
Kette wertlos — deshalb Tests mit echten (winzigen) GLB-Dateien, die hier
erzeugt werden. Kein Netz, keine Fremddatei.
"""
from __future__ import annotations

import json
import os
import struct
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools"))

import animations_import_check as checker  # noqa: E402


def write_glb(path: str, names: list[str]) -> None:
    """Minimales GLB mit einem JSON-Chunk und ohne BIN-Chunk."""
    doc = {"asset": {"version": "2.0"},
           "animations": [{"name": n} for n in names]}
    raw = json.dumps(doc).encode("utf-8")
    raw += b" " * ((4 - len(raw) % 4) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(raw)))
        f.write(struct.pack("<II", len(raw), 0x4E4F534A))
        f.write(raw)


def write_glb_with_bin(path: str, names: list[str]) -> None:
    """GLB mit BIN-Chunk VOR... nein: davor liegt JSON, hier JSON dann BIN.

    Testet, dass der Leser den JSON-Chunk nimmt und den BIN-Chunk ueberspringt.
    """
    doc = {"asset": {"version": "2.0"},
           "animations": [{"name": n} for n in names]}
    raw = json.dumps(doc).encode("utf-8")
    raw += b" " * ((4 - len(raw) % 4) % 4)
    binary = b"\x00" * 16
    total = 12 + 8 + len(raw) + 8 + len(binary)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(raw), 0x4E4F534A))
        f.write(raw)
        f.write(struct.pack("<II", len(binary), 0x004E4942))
        f.write(binary)


def catalog_clips() -> dict[str, list[str]]:
    with open(os.path.join(ROOT, "data", "animations.json"), encoding="utf-8") as f:
        cat = json.load(f)
    out: dict[str, list[str]] = {}
    for c in cat["clips"]:
        out.setdefault(c["source"], []).append(c["clip"])
    return out


class GlbLesen(unittest.TestCase):
    def test_liest_clipnamen(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "UAL1_Standard.glb")
            write_glb(p, ["Walk_Loop", "Idle_Loop"])
            self.assertEqual(checker.animations_of(p), ["Walk_Loop", "Idle_Loop"])

    def test_ueberspringt_bin_chunk(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "UAL1_Standard.glb")
            write_glb_with_bin(p, ["Jump_Start"])
            self.assertEqual(checker.animations_of(p), ["Jump_Start"])

    def test_lehnt_nicht_glb_ab(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "kaputt.glb")
            with open(p, "wb") as f:
                f.write(b"nicht glb")
            with self.assertRaises(ValueError):
                checker.animations_of(p)


class Pruefung(unittest.TestCase):
    def test_ohne_dateien_status_glb_fehlt(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            r = checker.check(directory=d)
            self.assertEqual(r["status"], "glb_fehlt")
            self.assertTrue(r["fehlende_dateien"])

    def test_vollstaendiger_katalog_ist_ok(self) -> None:
        clips = catalog_clips()
        with tempfile.TemporaryDirectory() as d:
            write_glb(os.path.join(d, "UAL1_Standard.glb"), clips["quaternius_ual1"])
            write_glb(os.path.join(d, "UAL2_Standard.glb"), clips["quaternius_ual2"])
            r = checker.check(directory=d)
            self.assertEqual(r["status"], "ok", r["clips_im_katalog_nicht_in_glb"])
            self.assertEqual(r["clips_im_katalog_nicht_in_glb"], [])

    def test_falscher_clipname_wird_gemeldet(self) -> None:
        clips = catalog_clips()
        with tempfile.TemporaryDirectory() as d:
            namen = list(clips["quaternius_ual1"])
            namen[0] = "Tippfehler_Loop"
            write_glb(os.path.join(d, "UAL1_Standard.glb"), namen)
            write_glb(os.path.join(d, "UAL2_Standard.glb"), clips["quaternius_ual2"])
            r = checker.check(directory=d)
            self.assertEqual(r["status"], "clip_namen_falsch")
            fehlend = [e["clip"] for e in r["clips_im_katalog_nicht_in_glb"]]
            self.assertIn(clips["quaternius_ual1"][0], fehlend)

    def test_ungenutzte_clips_werden_gemeldet_aber_nicht_geahndet(self) -> None:
        # Die Quaternius-Packs haben mehr Clips, als das Projekt nutzt. Das ist
        # kein Fehler — es soll nur sichtbar sein.
        clips = catalog_clips()
        with tempfile.TemporaryDirectory() as d:
            write_glb(os.path.join(d, "UAL1_Standard.glb"),
                      clips["quaternius_ual1"] + ["Nicht_Benutzt"])
            write_glb(os.path.join(d, "UAL2_Standard.glb"), clips["quaternius_ual2"])
            r = checker.check(directory=d)
            self.assertEqual(r["status"], "ok")
            self.assertIn("Nicht_Benutzt", r["clips_in_glb_nicht_im_katalog"])


class ExitCodes(unittest.TestCase):
    def run_tool(self, *args: str) -> subprocess.CompletedProcess:
        return subprocess.run(
            [sys.executable, os.path.join(ROOT, "tools", "animations_import_check.py"), *args],
            capture_output=True, text=True, check=False)

    def test_ohne_glb_exit_3(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            p = self.run_tool("--animations", d)
            self.assertEqual(p.returncode, 3, p.stdout + p.stderr)

    def test_json_ausgabe_ist_parsebar(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            p = self.run_tool("--animations", d, "--json")
            doc = json.loads(p.stdout)
            self.assertEqual(doc["status"], "glb_fehlt")

    def test_echter_katalog_ist_lesbar(self) -> None:
        clips = catalog_clips()
        with tempfile.TemporaryDirectory() as d:
            write_glb(os.path.join(d, "UAL1_Standard.glb"), clips["quaternius_ual1"])
            write_glb(os.path.join(d, "UAL2_Standard.glb"), clips["quaternius_ual2"])
            p = self.run_tool("--animations", d)
            self.assertEqual(p.returncode, 0, p.stdout + p.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
