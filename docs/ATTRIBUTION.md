# Attribution (für Auslieferung mit Fremddaten)

Der aktuelle Build enthält **einen** fremden Datensatz (VBB-Zugangsdaten,
`data/transit_stops.json`, CC BY 3.0) und **drei** MIT-Addons (Sky3D,
GodotImposter, Static Mesh Merger). Alles andere ist generiert (CC0/eigene
Autorenschaft). Die MIT-Zeilen sind Höflichkeit, nicht Pflicht — MIT verlangt
den Lizenztext, nicht die Nennung im Spiel.

Der folgende Text muss im Spiel sichtbar sein (About-Screen,
`scripts/ui/hud.gd` → Pause-Menü). Der ÖPNV-Absatz ist **Pflicht** (CC BY 3.0),
die übrigen Zeilen sind Vorsorge für den Fall, dass OSM-/CC0-Pakete ergänzt
werden.

```
Berlin Underground
OEPNV-Zugangsdaten: VBB / daten.berlin.de, CC BY 3.0
  (https://creativecommons.org/licenses/by/3.0/de/)
  Veraendert: auf das Weltfenster gefiltert, auf den Spielanker
  Alexanderplatz verschoben, latitude/longitude korrigiert.
Kartendaten (optional): © OpenStreetMap contributors, ODbL 1.0
Gebäudemodell (optional): Geoportal Berlin, 3D-Gebäude LoD2,
  Datenlizenz Deutschland – Zero 2.0
3D-Assets (optional, CC0 1.0): Kenney, Quaternius, ambientCG, Poly Haven
Tag/Nacht-Zyklus: Sky3D (MIT) · Mondtextur: GPoSM (MIT)
Editor-Plugins: GodotImposter (MIT), Static Mesh Merger (MIT)
Engine: Godot Engine 4.7.2 (MIT) · Tests: Gut (MIT)
Eigene Assets, Shader, Sounds: CC0 (eigene Autorenschaft)
```

## Nicht enthalten, aber vorbereitet (CC BY 4.0)

Die Milchstraßen-Textur aus Sky3D (`Milkyway.jpg`, ESO/S. Brunier, **CC BY
4.0**) ist **entfernt** worden. Wird sie wieder eingesetzt, ist dieser Satz im
About-Screen Pflicht:

```
The Milky Way panorama by ESO/S. Brunier, licensed under CC BY 4.0
and used in original and modified forms.
https://www.eso.org/public/images/eso0932a/
```

Die vollständige, dateigenaue Liste steht in `ASSETS_LICENSE_MANIFEST.md`
(Abschnitt 2a für den ÖPNV-Datensatz, 2b für die Addons).
