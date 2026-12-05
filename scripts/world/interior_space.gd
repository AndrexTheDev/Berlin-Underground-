class_name InteriorSpace
extends RefCounted
## Begehbarer Innenraum als reine Geometrie-Beschreibung — noch KEIN Knoten.
##
## Vorher gab es im ganzen Projekt keinen Innenraum: `grep -rEi "interior"`
## fand nur Kommentare, und der „Unterschlupf" war die Ecke am Alex, in der
## der Spieler spawnt. Jede Tür war Fassade, jedes Gebäude eine geschlossene
## Box. Damit war „Nachtleben" nicht darstellbar: ein Club ohne Innenraum ist
## eine Wand mit einem Schild.
##
## Warum eine eigene Beschreibung statt direkt Knoten
## --------------------------------------------------
## Ein Innenraum braucht **Fassade mit Loch, Boden, Wände, Decke, Licht und
## Kollision**. Würde `NightlifeBuilder` das alles selbst bauen, wäre es nicht
## testbar (Physik im Headless-Test ist langsam und rauscht). `InteriorSpace`
## liefert deshalb eine Liste von Boxen (`walls`, `floors`, `ceilings`,
## `fixtures`), die der Builder in Meshes und StaticBodies übersetzt. Tests
## prüfen die Liste — Geomtrie ohne Physik.
##
## Koordinaten: alle Angaben in **lokalen Metern**, Ursprung = Türschwelle auf
## Bodenhöhe (y = 0), Blickrichtung in −Z (hinein).
##
## Die drei Grundrisse, die das Nachtleben braucht:
##   * `room`      — ein Rechteck (Bar, Späti, kleiner Clubraum)
##   * `two_floor` — zwei Etagen mit Galerie (Berghain/Panorama Bar: unten
##                   Techno, oben House — der Höhenunterschied ist das Konzept)
##   * `labyrinth` — mehrere Räume um einen Gang (KitKat, Renate: „Raum für
##                   Raum anders", man soll sich verlaufen)

## Wandstärke (m). 0,3 m ist dick genug, dass der Spieler nicht durch die
## Kollision „schwimmt", und dünn genug, dass 30 m Gebäudetiefe passen.
const WALL: float = 0.3
## Höhe eines Geschosses (m).
const FLOOR_HEIGHT: float = 3.4
## Höhe der Tür (m). Der Spieler ist 1,8 m hoch, die Kapsel 1,7.
const DOOR_HEIGHT: float = 2.3
## Breite des Durchgangs (m).
const DOOR_WIDTH: float = 1.8
## Ab dieser Tiefe bekommt ein Raum ein eigenes Deckenlicht (jede 6 m).
const LIGHT_SPACING: float = 6.0

## Rechteck-Boxen: {min: Vector3, max: Vector3, kind: String}
var walls: Array[Dictionary] = []
var floors: Array[Dictionary] = []
var ceilings: Array[Dictionary] = []
## Lichtpunkte: {pos: Vector3, color: Color, energy: float, range: float}
var lights: Array[Dictionary] = []
## Bodenfläche in m², für Tests und HUD („wie viel ist begehbar").
var floor_area: float = 0.0
## Innenmaße der größten zusammenhängenden Fläche (x, z) — für die Kamera.
var extent: Vector2 = Vector2.ZERO


## Ein einzelner rechteckiger Raum mit einer Tür auf der +Z-Seite (der Straße
## zugewandt). `size` = Innenmaße (Breite x, Tiefe z), `height` = lichte Höhe.
static func room(size: Vector2, height: float = FLOOR_HEIGHT,
		door_offset: float = 0.0) -> InteriorSpace:
	var space := InteriorSpace.new()
	space._shell(size, height, door_offset)
	space.floor_area = size.x * size.y
	space.extent = size
	space._add_lights(size, height, 0.0)
	return space


## Zwei Etagen mit Galerie: unten die große Halle, oben ein schmalerer Balkon
## über die ganze Breite. Das ist Berghain/Panorama Bar: derselbe Bau, andere
## Etage, anderes Licht, andere Musik. Die Galerie ist über eine Treppe
## erreichbar, die als Rampe (begehbar, 34° Neigung) gebaut wird.
static func two_floor(size: Vector2, ground: float = 4.6,
		upper: float = 3.0, gallery_depth: float = 4.0) -> InteriorSpace:
	var space := InteriorSpace.new()
	space._shell(size, ground, 0.0)
	# Obergeschoss: gleiche Grundfläche, aber nur über der hinteren Hälfte —
	# sonst gäbe es keine Luft über der Haupttanzfläche (die Halle ist das,
	# was Berghain ausmacht: 18 m Höhe über dem Floor).
	var upper_size := Vector2(size.x, size.y * 0.55)
	space._shell_on_upper(upper_size, upper, ground, gallery_depth)
	space.floor_area = size.x * size.y + upper_size.x * upper_size.y
	space.extent = size
	space._add_lights(size, ground, 0.0)
	space._add_lights(upper_size, upper, ground)
	# Treppe als Rampe vom vorderen Teil nach oben. Neigung 0,34 (18,8°) liegt
	# sicher unter `floor_max_angle` (45°) — der Spieler läuft sie rauf und
	# runter, ohne zu springen.
	var ramp_len: float = ground / 0.34
	space.floors.append({
		"min": Vector3(-1.2, ground - 0.2, -size.y * 0.55 - ramp_len),
		"max": Vector3(1.2, ground, -size.y * 0.55),
		"kind": "ramp",
	})
	space.floor_area += 2.4 * ramp_len
	return space


## Labyrinth: ein Mittelgang, von dem links und rechts je zwei Räume abgehen.
## KitKat („Labyrinth aus Tanzflächen und einem kleinen Pool") und Renate
## („jedes Zimmer ein eigener Floor") sind so gebaut.
static func labyrinth(corridor: Vector2, rooms: int = 4,
		room_size: Vector2 = Vector2(7, 6), height: float = FLOOR_HEIGHT) -> InteriorSpace:
	var space := InteriorSpace.new()
	# Gang
	space._shell(corridor, height, 0.0)
	var area: float = corridor.x * corridor.y
	# Räume links und rechts, jeweils mit Tür zum Gang.
	var per_side: int = maxi(rooms / 2, 1)
	var step: float = corridor.y / float(per_side + 1)
	for side: int in 2:
		for i: int in per_side:
			var z_mid: float = -step * float(i + 1)
			var x_center: float = (corridor.x * 0.5 + room_size.x * 0.5) * (1.0 if side == 1 else -1.0)
			var offset := Vector3(x_center, 0.0, z_mid)
			space._box_room(room_size, height, offset, side)
			area += room_size.x * room_size.y
	space.floor_area = area
	space.extent = Vector2(corridor.x + room_size.x * 2.0, corridor.y)
	space._add_lights(corridor, height, 0.0)
	return space


# ------------------------------------------------------------------ Aufbau
## Außenhülle eines Raums: Boden, Decke, drei Wände, Vorderwand mit Türloch.
func _shell(size: Vector2, height: float, door_offset: float) -> void:
	var hx: float = size.x * 0.5
	var hz: float = size.y * 0.5
	floors.append({
		"min": Vector3(-hx, -0.2, -size.y),
		"max": Vector3(hx, 0.0, 0.0),
		"kind": "floor",
	})
	ceilings.append({
		"min": Vector3(-hx, height, -size.y),
		"max": Vector3(hx, height + WALL, 0.0),
		"kind": "ceiling",
	})
	# Rückwand und die beiden Seitenwände.
	walls.append({"min": Vector3(-hx, 0, -size.y - WALL),
		"max": Vector3(hx, height, -size.y), "kind": "wall"})
	walls.append({"min": Vector3(-hx - WALL, 0, -size.y),
		"max": Vector3(-hx, height, 0), "kind": "wall"})
	walls.append({"min": Vector3(hx, 0, -size.y),
		"max": Vector3(hx + WALL, height, 0), "kind": "wall"})
	# Vorderwand mit Türloch: links und rechts der Tür ein Stück Wand, darüber
	# ein Sturz. Ohne Sturz wäre die Fassade oben offen und man sähe von
	# draußen in den Raum (und umgekehrt der Nebel hinein).
	var door_x: float = door_offset
	var half_door: float = DOOR_WIDTH * 0.5
	var left_max: float = door_x - half_door
	if left_max > -hx:
		walls.append({"min": Vector3(-hx, 0, -WALL),
			"max": Vector3(left_max, height, 0), "kind": "wall"})
	var right_min: float = door_x + half_door
	if right_min < hx:
		walls.append({"min": Vector3(right_min, 0, -WALL),
			"max": Vector3(hx, height, 0), "kind": "wall"})
	walls.append({"min": Vector3(left_max, DOOR_HEIGHT, -WALL),
		"max": Vector3(right_min, height, 0), "kind": "wall"})


## Ein abgeschlossener Raum seitlich am Gang (Labyrinth). `side` = +1 rechts.
func _box_room(size: Vector2, height: float, offset: Vector3, side: int) -> void:
	var hx: float = size.x * 0.5
	var hz: float = size.y * 0.5
	var base := offset + Vector3(0, 0, 0)
	floors.append({
		"min": base + Vector3(-hx, -0.2, -hz),
		"max": base + Vector3(hx, 0.0, hz),
		"kind": "floor",
	})
	ceilings.append({
		"min": base + Vector3(-hx, height, -hz),
		"max": base + Vector3(hx, height + WALL, hz),
		"kind": "ceiling",
	})
	# Die Wand zum Gang hat eine Tür; alle anderen sind geschlossen.
	var near: float = -hx if side == 1 else hx
	var far: float = hx if side == 1 else -hx
	var half_door: float = DOOR_WIDTH * 0.5
	# Wand zum Gang: zwei Stücke plus Sturz.
	walls.append({"min": base + Vector3(minf(near, far) - (WALL if side == -1 else 0), 0, -hz),
		"max": base + Vector3(minf(near, far) + (WALL if side == 1 else 0), height, -half_door),
		"kind": "wall"})
	walls.append({"min": base + Vector3(minf(near, far) - (WALL if side == -1 else 0), 0, half_door),
		"max": base + Vector3(minf(near, far) + (WALL if side == 1 else 0), height, hz),
		"kind": "wall"})
	walls.append({"min": base + Vector3(minf(near, far) - (WALL if side == -1 else 0), DOOR_HEIGHT, -half_door),
		"max": base + Vector3(minf(near, far) + (WALL if side == 1 else 0), height, half_door),
		"kind": "wall"})
	# Außenwand (gegenüber dem Gang).
	var out_x: float = far
	walls.append({"min": base + Vector3(minf(out_x, out_x + (WALL if side == 1 else -WALL)), 0, -hz),
		"max": base + Vector3(maxf(out_x, out_x + (WALL if side == 1 else -WALL)), height, hz),
		"kind": "wall"})
	# Stirnwände.
	for z_edge: float in [-hz, hz]:
		walls.append({"min": base + Vector3(-hx, 0, z_edge - WALL * 0.5),
			"max": base + Vector3(hx, height, z_edge + WALL * 0.5), "kind": "wall"})
	lights.append({"pos": base + Vector3(0, height - 0.4, 0),
		"color": Color(1.0, 0.82, 0.62), "energy": 1.4, "range": 9.0})


## Obergeschoss mit Galerie über der hinteren Hälfte.
func _shell_on_upper(size: Vector2, height: float, ground: float,
		gallery_depth: float) -> void:
	var hx: float = size.x * 0.5
	var z_back: float = -size.y
	var z_front: float = -gallery_depth
	# Galerie-Boden (begehbar, trägt den Spieler).
	floors.append({
		"min": Vector3(-hx, ground - 0.25, z_back),
		"max": Vector3(hx, ground, z_front),
		"kind": "gallery",
	})
	ceilings.append({
		"min": Vector3(-hx, ground + height, z_back),
		"max": Vector3(hx, ground + height + WALL, 0.0),
		"kind": "ceiling",
	})
	# Brüstung an der offenen Kante: 1,1 m hoch, damit man nicht einfach
	# runterfällt, aber drüberschauen kann (Panorama!).
	walls.append({"min": Vector3(-hx, ground, z_front - WALL),
		"max": Vector3(hx, ground + 1.1, z_front), "kind": "railing"})


## Deckenlichter gleichmäßig verteilen. Der Abstand kommt aus LIGHT_SPACING;
## ein 30-m-Raum bekommt so fünf Lichtpunkte statt einem, was den Unterschied
## zwischen „ausgeleuchtete Halle" und „eine Glühbirne im Dunkeln" macht.
func _add_lights(size: Vector2, height: float, base_y: float) -> void:
	var cols: int = maxi(int(ceil(size.x / LIGHT_SPACING)), 1)
	var rows: int = maxi(int(ceil(size.y / LIGHT_SPACING)), 1)
	for cx: int in cols:
		for cz: int in rows:
			var x: float = -size.x * 0.5 + (float(cx) + 0.5) * (size.x / float(cols))
			var z: float = -size.y + (float(cz) + 0.5) * (size.y / float(rows))
			lights.append({
				"pos": Vector3(x, base_y + height - 0.5, z),
				"color": Color(1.0, 0.86, 0.70),
				"energy": 1.6,
				"range": LIGHT_SPACING * 1.6,
			})


## Alle Boxen in einer Liste (für Kollision und Meshes).
func boxes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append_array(walls)
	out.append_array(floors)
	out.append_array(ceilings)
	return out


## Anzahl der Boxen — für Budget-Tests (ein Innenraum darf nicht 400 Bodies
## erzeugen; die ganze Stadt liegt bei 180).
func box_count() -> int:
	return walls.size() + floors.size() + ceilings.size()
