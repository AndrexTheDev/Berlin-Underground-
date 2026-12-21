class_name WorldLayoutConfig
extends RefCounted
## Unveraenderliche, deterministische Weltlayout-Werte.
##
## WorldBuilder behaelt typisierte Kompatibilitaets-Aliase, damit Laufzeitcode,
## Werkzeuge und Tests dieselbe oeffentliche Konstantschnittstelle behalten.


const CHUNK_SIZE: float = 250.0
## Kein Raster mehr: die Welt ist so gross wie Berlin. `GRID_DIM` bleibt als
## Kompatibilitaetswert fuer Werkzeuge erhalten, die noch in Chunk-Indizes
## rechnen; die gueltigen Grenzen kommen aus `BerlinGeo.inside_city()`.
const GRID_DIM: int = 174                   # 174 * 250 m = 43,5 km (Ost-West)
const WORLD_HALF: float = CHUNK_SIZE * GRID_DIM * 0.5
const STREET_WIDTH: float = 14.0            # Hauptstrasse inkl. Parkstreifen
const SIDEWALK_WIDTH: float = 4.0
## Hoehe des Buergersteigs. Eigene Konstante, damit `ground_height()` und die
## Kollision nicht auseinanderlaufen koennen.
const SIDEWALK_Y: float = 0.18
## Wie weit `nearest_street_point()` die Strasse entlang rueckt, wenn die
## Eingabe schon auf der Strassenmitte liegt (sonst kaeme sie selbst zurueck).
const STREET_OFFSET_DEFAULT: float = 8.0
const PARCEL_GAP: float = 1.6   # Mindestabstand zweier Gebaeude in einer Parzelle (m)
const LANE_OFFSET: float = 3.4
const PLAZA_CENTER := Vector3(0.0, 0.0, 0.0)
const PLAZA_RADIUS: float = 92.0
const SKYLINE_SEED: int = 0xBEEF12
## Innenblock-Nebenstrassen: Der Chunk-Innenbereich wurde bisher als EIN
## 2x2-Raster bebaut. Jetzt sind es 2x2 **Baubloecke**, getrennt durch zwei
## schmale gepflasterte Nebenstrassen, die sich in der Chunkmitte kreuzen.
##
## Breite 7 m (eine Spur, Anliegerverkehr) — Kopfsteinpflaster statt Asphalt,
## kein Buergersteigfreiraum, damit die Bebauung dicht bleibt. Der Wert ist
## bewusst KEIN Vielfaches der Hauptstrassenbreite: die Nebenstrasse ist am
## Pflaster erkennbar.
const SIDE_STREET_WIDTH: float = 7.0
## Baubloecke je Chunkachse. 2 heisst: vier Bloecke, getrennt durch die beiden
## Innenblock-Nebenstrassen. Die RNG-Reihenfolge bleibt gegenueber dem alten
## 2x2-Parzellenraster unveraendert (4 Lots, gleiche Aufrufe) — nur die Lage
## der Lots rueckt nach aussen, damit die Nebenstrasse dazwischen Platz hat.
const LOTS_PER_AXIS: int = 2
## Hoehe des Pflasterbelags ueber dem Asphalt. Winzig, aber noetig: der
## Chunkboden ist eine durchgehende Platte, deckungsgleiche Flaechen flackern.
const SIDE_STREET_LIFT: float = 0.02


## Wasseroberflaeche des Flusses. Die Kollision liegt hier — nicht bei y = 0.
## Gemessen war die Welt vorher flach (Raycast ueber 34 969 Punkte: Boden immer
## y = 0, Wasser und Bruecken gab es in der Kollision nicht), waehrend
## `ground_height()` fuer den Fluss -1,2 m und fuer Bruecken 1,6 m behauptete.
const WATER_Y: float = -1.2
## Fahrbahnoberflaeche der Bruecken: STRASSENBUENDIG (0,0).
##
## Erste Fassung lag 1,6 m ueber dem Wasser. Gemessen blieb der Spieler an der
## Kante stehen: `move_and_slide()` klettert keine 1,6-m-Stufe, und ein Sprung
## aus dem Stand schafft 0,81 m. Das Deck liegt jetzt auf Strassenhoehe; das
## Wasser (-1,2 m) darunter ist der einzige Hoehenunterschied.
const BRIDGE_Y: float = 0.0
## Das Deck ragt auf beiden Ufern ueber das Wasser hinaus: sonst bleibt an der
## Fuge zwischen Deck und Buergersteig eine Kante, an der man in den Fluss
## faellt (genau das war der gemeldete 12-m-Sturz).
const BRIDGE_DECK_OVERHANG: float = 8.0
## Halbe Breite des Brueckendecks quer zur Strasse (die Fahrbahn ist 14 m breit,
## dazu je 1,5 m Gelaender/Kappe). Das Deck ragt damit 1,5 m ueber die
## Buergersteigkante, sonst faellt man an der Fuge zwischen Deck und Ufer.
const BRIDGE_DECK_EXTRA: float = 1.5
