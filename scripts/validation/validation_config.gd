class_name ValidationConfig
extends RefCounted
## Schwellenwerte und Kategorie-Profile fuer die geometrische Validierung.
##
## EINE Stelle fuer alle Zahlen. Wer eine Toleranz aendern will, aendert sie
## hier und nicht in drei Validatoren. Die Profile sind Richtwerte aus dem
## Projekt, keine erfundenen Idealmase: die Spannen sind so gewaehlt, dass die
## tatsaechlich gebauten Assets hindurchpassen (gemessen an den Parzellen aus
## `WorldBuilder.get_parcels()`, siehe `docs/VALIDATION.md`).

# ------------------------------------------------------------- Global
## Faktor, ab dem eine Abmessung als "voellig falsch skaliert" gilt.
## 0.25 bedeutet: ein Fahrzeug, das ein Viertel seiner Sollbreite hat, ist ein
## Fehler und keine Toleranz. 4.0 ist die andere Richtung (vierfach zu gross).
const SCALE_FACTOR_MIN: float = 0.25
const SCALE_FACTOR_MAX: float = 4.0

## Einzelachsen-Skalierung. Darunter ist der Node kollabiert (Godot rechnet
## dann mit entarteten Normals), darueber ist fast immer ein Importfehler
## (Meter/Dezimeter verwechselt ergibt Faktor 10-100).
const AXIS_SCALE_MIN: float = 0.001
const AXIS_SCALE_MAX: float = 100.0

## Erlaubte Abweichung des AABB-Unterkante von y = 0 (Pivot am Boden).
## 0.35 m: ein Baumstamm darf leicht einsinken, ein Gebaeude mit 2 m
## Pivot-Versatz schwebt sichtbar. Der Wert ist bewusst groesser als
## `LAYOUT_HEIGHT_JUMP`, weil hier der Modell-Pivot gemeint ist und nicht der
## Anschluss zwischen zwei Kacheln.
const MAX_PIVOT_OFFSET: float = 0.35

## Ab so grosser Abweichung ueber `MAX_PIVOT_OFFSET` wird es ERROR statt WARN.
const PIVOT_OFFSET_ERROR: float = 1.5

# ------------------------------------------------------------- Layout
## Sicherheitsabstand, den ein Gebaeude von einer Fahrbahn halten muss.
## 0.5 m: der Buergersteig ist selbst der Puffer, aber ein Gebaeude, das in die
## Fahrbahn hineinragt, blockiert sie sofort.
const ROAD_MARGIN: float = 0.5

## Zulaessige Ueberlappung zweier Gebaeude. Berliner Blocks stehen Wand an
## Wand, 2 cm Durchdringung sind normal (Rundung), 20 cm sind ein Fehler.
const BUILDING_OVERLAP_TOLERANCE: float = 0.2

## Zulaessiger Hoehensprung an Strassen-/Gehweg-/Chunk-Uebergaengen.
##
## 0.2 m statt 0.15: der Berliner Bordstein ist 0.18 m hoch (`SIDEWALK_Y`) und
## ist eine gewollte Stufe — beim Uebergang Strasse/Gehweg gibt es sie an jeder
## Kreuzung. Mit 0.15 wurde jeder dieser Uebergaenge gemeldet; gemessen waren
## es 5 Warnungen pro 25 Kacheln fuer einen Zustand, den die Stadt so hat.
##
## Alles ueber 0.2 m ist eine Stufe, ueber die der Spieler nicht laeuft.
const HEIGHT_JUMP: float = 0.2

## Ab diesem Sprung ist es ERROR statt WARN.
const HEIGHT_JUMP_ERROR: float = 1.0

# ------------------------------------------------------------- Physik
## Verhaeltnis Collider-Kante zu Mesh-Kante. Ein Collider, der weniger als ein
## Viertel des Meshes abdeckt, laesst den Spieler durch die Wand; einer, der
## mehr als das Vierfache ist, sperrt den halben Buergersteig.
const COLLIDER_RATIO_MIN: float = 0.25
const COLLIDER_RATIO_MAX: float = 4.0

## Freiraum, den ein Spawn-Punkt braucht: mindestens so viel Platz in jede
## Richtung, bevor ein Hindernis kommt.
const SPAWN_CLEARANCE: float = 1.2

## Wie weit ueber dem Spawn nach Boden gesucht wird, und wie weit darunter.
## Der Abstand zur Sohle muss innerhalb `GROUND_TOLERANCE` liegen, sonst
## schwebt der Spawn oder steckt im Boden.
const GROUND_PROBE_UP: float = 30.0
const GROUND_PROBE_DOWN: float = 5.0
const GROUND_TOLERANCE: float = 0.6

# ------------------------------------------------------------- Profile
## Kategorie-Profile: erwartete Abmessungen in Metern (x = Breite,
## y = Hoehe, z = Tiefe). `min`/`max` sind die Akzeptanzspanne, `nominal` der
## Richtwert fuer die Fehlermeldung ("2.1 m statt 4.5 m").
##
## Die Werte stammen aus dem Projekt: Fahrzeuge sind 1.8-2.0 m breit,
## Berliner Altbau-Gebaeude 18-24 m hoch, Strassen 14-18 m (siehe
## `StreetGrid.MAJOR_NS`).
const PROFILES: Dictionary = {
	"vehicle": {
		"nominal": Vector3(1.9, 1.6, 4.5),
		"min": Vector3(1.4, 1.0, 3.0),
		"max": Vector3(2.6, 2.6, 7.5),
	},
	"pedestrian": {
		"nominal": Vector3(0.6, 1.8, 0.5),
		"min": Vector3(0.3, 1.2, 0.25),
		"max": Vector3(1.1, 2.2, 1.0),
	},
	# Die Gebaeude-Profile sind an der ECHTEN Parzellenverteilung kalibriert,
	# nicht geschaetzt. Messung (2026-12-01, 177 Parzellen aus 25 Kacheln um
	# den Alexanderplatz):
	#   Breite x   28.7 .. 43.9 m   (p50 28.7)
	#   Tiefe  z   38.6 .. 70.9 m   (p50 54.4)
	#   Hoehe  y   10.7 .. 23.5 m   (p50 17.1)
	#
	# Berliner Blocks sind Zeilenbauten: die Tiefe ist mehr als die doppelte
	# Breite. Ein Profil mit 24 m Tiefe (der erste Versuch) meldete deshalb
	# jedes zweite Gebaeude als falsch dimensioniert — der Fehler lag im
	# Profil, nicht in der Karte.
	"building_small": {
		"nominal": Vector3(28.7, 17.1, 54.4),
		"min": Vector3(15.0, 8.0, 25.0),
		"max": Vector3(50.0, 30.0, 80.0),
	},
	"building_large": {
		"nominal": Vector3(43.9, 23.5, 70.9),
		"min": Vector3(25.0, 15.0, 45.0),
		"max": Vector3(80.0, 45.0, 110.0),
	},
	# `building_block` ist das Profil, das die Karte TATSAECHLICH baut.
	#
	# Warum es das braucht: die Parzellen sind EINE Familie, keine zwei. Der
	# Versuch, sie nach Groesse in `building_small`/`building_large` zu
	# trennen, erzeugte 16 Fehlalarme — Breite 28.7/43.9, Tiefe 38-71 und
	# Hoehe 10.7-23.5 sind ein Kontinuum, keine zwei Klassen. Ein Profil mit
	# der gemessenen Spanne plus Toleranz ist die ehrliche Beschreibung.
	#
	# Spanne = gemessener Bereich mit 30 % Luft nach unten und 40 % nach oben.
	# Ein Gebaeude ausserhalb ist dann wirklich auffaellig und nicht Opfer
	# einer willkuerlichen Klassengrenze.
	"building_block": {
		"nominal": Vector3(28.7, 17.1, 54.4),
		"min": Vector3(20.0, 7.0, 27.0),
		"max": Vector3(62.0, 33.0, 100.0),
	},
	"prop_tree": {
		"nominal": Vector3(4.5, 8.0, 4.5),
		"min": Vector3(1.5, 3.0, 1.5),
		"max": Vector3(12.0, 24.0, 12.0),
	},
	"prop_street": {
		"nominal": Vector3(0.3, 4.0, 0.3),
		"min": Vector3(0.1, 1.0, 0.1),
		"max": Vector3(2.0, 12.0, 2.0),
	},
	"road_segment": {
		"nominal": Vector3(14.0, 0.2, 14.0),
		"min": Vector3(3.0, 0.0, 3.0),
		"max": Vector3(30.0, 1.0, 30.0),
	},
}


## Profil holen. Gibt `null` zurueck, wenn die Kategorie unbekannt ist — ein
## Validator, der dann stillschweigend alles durchlaesst, waere schlimmer als
## eine Fehlermeldung.
static func profile(category: String) -> Variant:
	return PROFILES.get(category, null)


static func has_profile(category: String) -> bool:
	return PROFILES.has(category)


## Alle bekannten Kategorien, sortiert (deterministisch fuer Berichte).
static func categories() -> Array[String]:
	var out: Array[String] = []
	for key: String in PROFILES.keys():
		out.append(key)
	out.sort()
	return out
