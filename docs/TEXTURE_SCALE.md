# Metrische Texturskalierung

Wie gross eine Texturkachel auf einer Wand oder einem Boden tatsächlich ist —
und warum das drei Runden lang falsch war.

## Das Problem

`assets/textures/manifest.json` enthält seit der Materialbeschaffung für jeden
Satz die gemessene Kantenlänge der Kachel in Metern (`tile_meters`):

| Materialsatz | Datei | Kachel deckt |
|---|---|---|
| `klinker` | `bricks066_color.jpg` | 2,4 m |
| `beton` | `concrete012_color.jpg` | 3,6 m |
| `altbau` | `ground037_color.jpg` | 12,0 m |
| `plattenbau` | `concrete012_color.jpg` | 10,8 m |
| `asphalt` | `asphalt021_color.jpg` | 9,6 m |

Diese Werte wurden in Runde I gegen die tatsächlichen Pixelgrössen geprüft
(ein 24-cm-Ziegel bei 512 px auf 2,4 m ergibt 51 px — nachgemessen, nicht
geschätzt).

**Nur hat sie niemand gelesen.** `grep -rn "tile_meters" --include=*.gd` gab
null Treffer. Jede Stelle setzte ihren UV-Faktor stattdessen von Hand, und
jede lag daneben:

| Stelle | vorher | effektiv | soll | Faktor |
|---|---|---|---|---|
| Fassade Klinker | fest 3,0 im Mesh × 0,5 im Material | 6,0 m | 2,4 m | 2,5× zu grob |
| Fassade Altbau | dieselbe Kette | 6,0 m | 12,0 m | 2× zu fein |
| Nebenstrasse | `uv1_scale` (6, 6) auf 250 m | 41,7 m | 2,4 m | 17× zu grob |
| Boden | `uv1_scale` 24 auf 250 m | 10,4 m | 9,6 m | 1,1× (ok) |
| Clubfront | `uv1_scale` 0,4 auf 20 m | 50,0 m | 3,6 m | 14× zu grob |
| Club-Innenraum | `uv1_scale` 0,6 auf 7 m | 11,7 m | 3,6 m | 3,3× zu grob |

Beim Klinker war die Ziegelfuge damit 20 px breit statt 51. Das in Runde I
beschaffte PBR-Relief war vorhanden, aber unsichtbar — die Wand wirkte wie
eine gestrichene Fläche.

## Die Regel

1. **`PbrTextures.tile_meters(set_name)`** ist die einzige Quelle der Wahrheit.
   Rückgabe `0.0` heisst „unbekannt".
2. **UVs im Mesh** werden metrisch erzeugt: `uv = meter / kachel`. Das geht
   nur, wenn das Mesh seine echten Masse kennt (Fassade) oder der Aufrufer sie
   kennt (Boden, Strasse, Box-Wände).
3. **`uv1_scale` im Material** bleibt `Vector3.ONE`, wenn die UVs schon
   metrisch sind. Zwei Skalierungen hintereinander sind immer ein Fehler.
4. **`BoxMesh` und `PlaneMesh` haben UV 0…1 pro Seite**, unabhängig von der
   Grösse. Dort *muss* `uv1_scale` die Wiederholungen auf der ganzen Fläche
   enthalten: `grösse_in_meter / kachel`.

## Die Tests

`tests/test_facade_texture_scale.gd` (10 Tests) hält die Kette fest:

- Manifest wird gelesen, unbekanntes Material meldet `0.0`
- Klinker (2,4 m) und Altbau-Putz (12,0 m) bekommen verschiedene Maße
- die Klinkerfuge ist auf 512 px zwischen 20 und 120 px breit
- das Fassadenmaterial skaliert nicht doppelt (`uv1_scale == ONE`)
- ohne Manifest gibt es einen brauchbaren Rückfall, keine Division durch 0
- Nebenstrasse: quer und längs exakt dieselbe Kachelgrösse
- Boden bleibt innerhalb 25 % des Manifestwerts
- Clubfront: quer und hoch gleich, zwischen 1,5 und 6 m
- Innenraum: zwischen 1,5 und 6 m

## Was das nicht löst

Die Karten sind 512×512. Bei 2,4 m Kachel sind das 4,7 mm je Pixel — für eine
Fassade in Sichtweite ausreichend (eine Ziegelfuge hat 51 px), für eine
Nahaufnahme aus 30 cm nicht. Höher aufgelöste Karten würden das Repo-Budget
(1 GB, aktuell 5,94 MB Assets) sprengen; die Alternative wäre ein
Detail-Material, das nur nah greift. Das ist offen, aber kein Fehler.
