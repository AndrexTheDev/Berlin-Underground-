class_name WeaponBuilder
extends RefCounted
## Baut alle Werkbank-Modelle prozedural: Waffen, Aufsaetze, Nahkampfteile und
## die Werkbank selbst. Keine `.glb`, keine Textur — nur `BoxMesh`/`CylinderMesh`
## mit Farbfaktoren.
##
## Warum prozedural und nicht als Modellpaket (Quaternius/Kenney, CC0): das
## THIN-REPO-Protokoll dieses Projekts laesst keine Binaerdateien zu, und ein
## Waffenpaket waere genau das. Die Formen sind absichtlich grob — sie muessen
## auf einer Onboard-GPU in der Werkbank-Vorschau lesbar sein, nicht schoen.
##
## Jedes Modell ist ein `Node3D` mit Kindern, die `MeshInstance3D` sind, und
## traegt einen `Marker3D`-Socket je Aufsatzplatz. Der Aufbau ist damit
## derselbe wie bei gekauften Assets (`Socket_Optic` etc.), nur ohne Datei.

const SLOT_MARKERS := {
	"optic": Vector3(0.0, 0.055, -0.05),
	"muzzle": Vector3(0.0, 0.030, -0.40),
	"underbarrel": Vector3(0.0, -0.030, -0.22),
	"magazine": Vector3(0.0, -0.070, -0.06),
	"stock": Vector3(0.0, 0.015, 0.30),
}

const MATERIAL_KEYS := {
	"metal_dark": Color(0.16, 0.17, 0.19),
	"metal_mid": Color(0.34, 0.35, 0.37),
	"polymer": Color(0.10, 0.10, 0.12),
	"wood": Color(0.42, 0.29, 0.16),
	"tape": Color(0.52, 0.50, 0.44),
	"accent": Color(0.72, 0.18, 0.14),
	"glass": Color(0.20, 0.45, 0.60),
	"steel": Color(0.55, 0.57, 0.60),
	"bench": Color(0.30, 0.21, 0.13),
}

## Materialien werden geteilt: 20 Waffen x 9 Materialien waere sonst 180
## Material-Ressourcen, die je einen eigenen Draw-Call-Zustand erzwingen.
static var _materials: Dictionary = {}


static func material(key: String) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = MATERIAL_KEYS.get(key, Color(0.5, 0.5, 0.5))
	# Keine Textur, kein Normal-Map: der Mobile-Renderer soll nichts nachladen.
	mat.roughness = 0.65 if key != "glass" else 0.15
	mat.metallic = 0.0 if key in ["polymer", "wood", "tape", "bench"] else 0.45
	_materials[key] = mat
	return mat


## Setzt den Material-Cache zurueck — nur fuer Tests, die Draw-Call-Zahlen
## vergleichen. Im Spiel nie aufrufen.
## Oeffentlich fuer Tests und fuer die Werkbank-Vorschau, die neu aufgebaute
## Modelle ohne den alten Cache pruefen will.
static func reset_materials() -> void:
	_reset_materials()


static func _reset_materials() -> void:
	_materials.clear()


static func _box(parent: Node3D, size: Vector3, pos: Vector3, key: String,
		rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material(key)
	node.position = pos
	node.rotation = rot
	parent.add_child(node)
	return node


static func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3,
		key: String, rot: Vector3 = Vector3(PI * 0.5, 0.0, 0.0)) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material(key)
	node.position = pos
	node.rotation = rot
	parent.add_child(node)
	return node


## Echtes 3D-Modell je Waffe (Kenney „Weapon Pack", CC0 — Lizenz in
## `assets/weapons/LICENSE-CC0.txt`).
##
## Die Spiel-IDs (`pistol`, `shotgun`, `smg`) sind nicht die Dateinamen des
## Packs; `smg` heisst dort `uzi`. Die Zuordnung steht deshalb hier und nicht
## im Dateinamen.
const WAFFEN_MODELLE := {
	"pistol": "res://assets/weapons/pistol.glb",
	"shotgun": "res://assets/weapons/shotgun.glb",
	"smg": "res://assets/weapons/uzi.glb",
	"rifle": "res://assets/weapons/machinegun.glb",
	"sniper": "res://assets/weapons/sniper.glb",
	"knife": "res://assets/weapons/knife_sharp.glb",
	"launcher": "res://assets/weapons/rocketlauncher.glb",
	"grenade": "res://assets/weapons/grenade.glb",
}

const WAFFEN_VARIANTEN := {
	"pistol_silenced": "res://assets/weapons/pistolSilencer.glb",
	"smg_silenced": "res://assets/weapons/uziSilencer.glb",
	"smg_long": "res://assets/weapons/uziLong.glb",
	"smg_long_silenced": "res://assets/weapons/uziLongSilencer.glb",
	"smg_gold": "res://assets/weapons/uziGold.glb",
	"smg_silenced_gold": "res://assets/weapons/uziSilencerGold.glb",
	"smg_long_gold": "res://assets/weapons/uziLongGold.glb",
	"smg_long_silenced_gold": "res://assets/weapons/uziLongSilencerGold.glb",
	"shotgun_short": "res://assets/weapons/shotgunShort.glb",
	"sniper_sand": "res://assets/weapons/sniperSand.glb",
	"rifle_launcher": "res://assets/weapons/machinegunLauncher.glb",
	"launcher_modern": "res://assets/weapons/rocketlauncherModern.glb",
	"launcher_side": "res://assets/weapons/rocketlauncherSide.glb",
	"knife_smooth": "res://assets/weapons/knife_smooth.glb",
	"knife_round_sharp": "res://assets/weapons/knifeRound_sharp.glb",
	"knife_round_smooth": "res://assets/weapons/knifeRound_smooth.glb",
	"grenade_vintage": "res://assets/weapons/grenadeVintage.glb",
	"flamethrower_long": "res://assets/weapons/flamethrower_long.glb",
}

## Die Kenney-Waffen sind deutlich groesser als die prozeduralen Ersatzmodelle
## (Pistole 0.29 m lang gegen vorher 0.30 m — passt; Maschinenpistole 0.27 m,
## Gewehr 0.60 m). Sie werden auf **1:1** gesetzt: eine Waffe in der Hand ist
## ein Objekt, dessen Groesse jeder kennt, und ein falsch skalierter Lauf
## faellt sofort auf.
const WAFFEN_MASSSTAB: float = 1.0

static var _waffen_cache: Dictionary = {}


static func variant_model_path(weapon_id: String, has_silencer: bool = false,
		tier: int = 0, compact_stock: bool = false) -> String:
	match weapon_id:
		"pistol":
			if has_silencer or tier >= 2:
				return String(WAFFEN_VARIANTEN.get("pistol_silenced", WAFFEN_MODELLE["pistol"]))
		"smg":
			if has_silencer and tier >= 3:
				return String(WAFFEN_VARIANTEN["smg_long_silenced_gold"])
			if has_silencer and tier >= 2:
				return String(WAFFEN_VARIANTEN["smg_silenced_gold"])
			if has_silencer and tier >= 1:
				return String(WAFFEN_VARIANTEN["smg_long_silenced"])
			if has_silencer:
				return String(WAFFEN_VARIANTEN["smg_silenced"])
			if tier >= 3:
				return String(WAFFEN_VARIANTEN["smg_long_gold"])
			if tier >= 2:
				return String(WAFFEN_VARIANTEN["smg_gold"])
			if tier >= 1:
				return String(WAFFEN_VARIANTEN["smg_long"])
		"shotgun":
			if tier >= 3:
				return String(WAFFEN_VARIANTEN["flamethrower_long"])
			if compact_stock or tier >= 2:
				return String(WAFFEN_VARIANTEN["shotgun_short"])
		"sniper":
			if tier >= 2:
				return String(WAFFEN_VARIANTEN["sniper_sand"])
		"rifle":
			if tier >= 2:
				return String(WAFFEN_VARIANTEN["rifle_launcher"])
		"launcher":
			if tier >= 2:
				return String(WAFFEN_VARIANTEN["launcher_modern"])
			if tier >= 1:
				return String(WAFFEN_VARIANTEN["launcher_side"])
		"knife":
			if tier >= 2:
				return String(WAFFEN_VARIANTEN["knife_round_smooth"])
			if tier >= 1:
				return String(WAFFEN_VARIANTEN["knife_smooth"])
		"grenade":
			if tier >= 2:
				return String(WAFFEN_VARIANTEN["grenade_vintage"])
	return String(WAFFEN_MODELLE.get(weapon_id, ""))


static func uses_built_in_silencer(weapon_id: String, has_silencer: bool, tier: int = 0) -> bool:
	var chosen: String = variant_model_path(weapon_id, has_silencer, tier, false)
	return chosen.contains("Silencer")


## Laedt das Modell einer Waffe, oder null wenn es keines gibt.
static func _waffen_modell(weapon_id: String, has_silencer: bool = false,
		tier: int = 0, compact_stock: bool = false) -> Node3D:
	var pfad: String = variant_model_path(weapon_id, has_silencer, tier, compact_stock)
	if pfad.is_empty():
		return null
	if not _waffen_cache.has(pfad):
		_waffen_cache[pfad] = load(pfad) as PackedScene
	var ps: PackedScene = _waffen_cache.get(pfad) as PackedScene
	if ps == null:
		return null
	var inst: Node3D = ps.instantiate() as Node3D
	if inst == null:
		return null
	inst.scale = Vector3.ONE * WAFFEN_MASSSTAB
	return inst


## Baut das Sichtmodell einer Schusswaffe mit allen Aufsatz-Sockets.
static func build_firearm(weapon_id: String, has_silencer: bool = false,
		tier: int = 0, compact_stock: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "Weapon_%s" % weapon_id
	# Echtes Modell, wenn vorhanden. Die Sockets (Muendung, Optik, Magazin)
	# kommen in jedem Fall aus `_make_sockets()` — ihre Lage ist relativ zum
	# Waffenursprung und damit unabhaengig davon, ob ein Modell oder der
	# prozedurale Ersatz darunter haengt.
	var modell: Node3D = _waffen_modell(weapon_id, has_silencer, tier, compact_stock)
	if modell != null:
		modell.name = "Modell"
		root.add_child(modell)
		var sockets := _make_sockets(root)
		root.set_meta(&"sockets", sockets)
		return root
	match weapon_id:
		"pistol":
			_box(root, Vector3(0.052, 0.062, 0.26), Vector3.ZERO, "metal_dark")
			_box(root, Vector3(0.044, 0.115, 0.06), Vector3(0.0, -0.075, 0.075), "polymer",
				Vector3(-0.18, 0.0, 0.0))
			_box(root, Vector3(0.030, 0.030, 0.10), Vector3(0.0, 0.004, -0.16), "metal_mid")
		"shotgun":
			_box(root, Vector3(0.070, 0.080, 0.62), Vector3.ZERO, "metal_dark")
			_box(root, Vector3(0.058, 0.055, 0.30), Vector3(0.0, -0.055, -0.14), "wood")
			_box(root, Vector3(0.050, 0.120, 0.07), Vector3(0.0, -0.080, 0.20), "wood",
				Vector3(-0.16, 0.0, 0.0))
			_box(root, Vector3(0.038, 0.038, 0.26), Vector3(0.0, 0.020, -0.42), "metal_mid")
		"smg":
			_box(root, Vector3(0.060, 0.070, 0.34), Vector3.ZERO, "metal_dark")
			_box(root, Vector3(0.040, 0.150, 0.055), Vector3(0.0, -0.100, -0.02), "polymer")
			_box(root, Vector3(0.045, 0.055, 0.16), Vector3(0.0, 0.010, 0.20), "polymer")
			_box(root, Vector3(0.028, 0.028, 0.14), Vector3(0.0, 0.020, -0.28), "metal_mid")
		_:
			# Unbekannte ID: neutraler Klotz, damit nie ein leeres Node entsteht.
			_box(root, Vector3(0.05, 0.06, 0.30), Vector3.ZERO, "metal_mid")
	var sockets := _make_sockets(root)
	root.set_meta(&"sockets", sockets)
	return root


static func _make_sockets(root: Node3D) -> Array[String]:
	var out: Array[String] = []
	for slot: String in SLOT_MARKERS.keys():
		var marker := Marker3D.new()
		marker.name = "Socket_%s" % slot.capitalize()
		marker.position = SLOT_MARKERS[slot]
		root.add_child(marker)
		out.append(slot)
	return out


## Baut das Mesh eines Aufsatzes. Grob, aber die Silhouette muss erkennbar sein:
## ein Schalldaempfer ist ein Rohr, ein Zielfernrohr ein Zylinder mit Linsen.
static func build_attachment(attachment_id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Attach_%s" % attachment_id
	match attachment_id:
		"optic_reddot":
			_box(root, Vector3(0.045, 0.030, 0.060), Vector3.ZERO, "metal_mid")
			_box(root, Vector3(0.034, 0.024, 0.008), Vector3(0.0, 0.010, -0.032), "glass")
		"optic_scope":
			_cyl(root, 0.020, 0.150, Vector3.ZERO, "metal_mid", Vector3(PI * 0.5, 0.0, 0.0))
			_cyl(root, 0.022, 0.012, Vector3(0.0, 0.0, -0.080), "glass", Vector3(PI * 0.5, 0.0, 0.0))
			_box(root, Vector3(0.030, 0.026, 0.030), Vector3(0.0, -0.022, 0.0), "metal_dark")
		"muzzle_suppressor":
			_cyl(root, 0.024, 0.170, Vector3.ZERO, "metal_dark", Vector3(PI * 0.5, 0.0, 0.0))
			_cyl(root, 0.026, 0.014, Vector3(0.0, 0.0, -0.086), "metal_mid", Vector3(PI * 0.5, 0.0, 0.0))
		"muzzle_compensator":
			_box(root, Vector3(0.036, 0.036, 0.055), Vector3.ZERO, "metal_mid")
			for i in 3:
				_box(root, Vector3(0.040, 0.008, 0.010), Vector3(0.0, 0.012, -0.018 + 0.016 * i), "metal_dark")
		"underbarrel_grip":
			_box(root, Vector3(0.026, 0.110, 0.030), Vector3(0.0, -0.055, 0.0), "polymer")
		"underbarrel_laser":
			_box(root, Vector3(0.022, 0.022, 0.055), Vector3.ZERO, "metal_dark")
			_box(root, Vector3(0.010, 0.010, 0.004), Vector3(0.0, 0.0, -0.030), "accent")
		"magazine_extended":
			if not _attach_part_glb(root, "res://assets/weapons/ammo_sniper.glb", 0.14):
				_box(root, Vector3(0.042, 0.130, 0.055), Vector3(0.0, -0.065, 0.0), "polymer")
		"magazine_quick":
			if not _attach_part_glb(root, "res://assets/weapons/ammo_machinegunLauncher.glb", 0.12):
				_box(root, Vector3(0.040, 0.070, 0.050), Vector3(0.0, -0.035, 0.0), "polymer")
				_box(root, Vector3(0.044, 0.010, 0.054), Vector3(0.0, -0.070, 0.0), "accent")
		"stock_heavy":
			_box(root, Vector3(0.048, 0.070, 0.190), Vector3(0.0, 0.0, 0.095), "wood")
			_box(root, Vector3(0.056, 0.085, 0.020), Vector3(0.0, 0.0, 0.190), "polymer")
		"stock_folding":
			_box(root, Vector3(0.020, 0.050, 0.150), Vector3(0.0, 0.0, 0.075), "metal_mid")
			_box(root, Vector3(0.048, 0.060, 0.016), Vector3(0.0, 0.0, 0.150), "polymer")
		_:
			_box(root, Vector3(0.030, 0.030, 0.040), Vector3.ZERO, "metal_mid")
	return root


static func _attach_part_glb(parent: Node3D, pfad: String, ziel_laenge: float) -> bool:
	if not ResourceLoader.exists(pfad):
		return false
	if not _waffen_cache.has(pfad):
		_waffen_cache[pfad] = load(pfad) as PackedScene
	var ps: PackedScene = _waffen_cache.get(pfad) as PackedScene
	if ps == null:
		return false
	var inst: Node3D = ps.instantiate() as Node3D
	if inst == null:
		return false
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := Vector3(-1e9, -1e9, -1e9)
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var xf: Transform3D = mi.transform
		var bb: AABB = mi.mesh.get_aabb()
		for e in 8:
			var p: Vector3 = bb.position + bb.size * Vector3(
				1.0 if (e & 1) else 0.0, 1.0 if (e & 2) else 0.0,
				1.0 if (e & 4) else 0.0)
			var w: Vector3 = xf * p
			lo = Vector3(minf(lo.x, w.x), minf(lo.y, w.y), minf(lo.z, w.z))
			hi = Vector3(maxf(hi.x, w.x), maxf(hi.y, w.y), maxf(hi.z, w.z))
	var max_dim: float = maxf(hi.x - lo.x, maxf(hi.y - lo.y, hi.z - lo.z))
	if max_dim <= 0.0001:
		inst.free()
		return false
	var f: float = ziel_laenge / max_dim
	inst.scale = Vector3.ONE * f
	inst.position = -(lo + hi) * 0.5 * f
	parent.add_child(inst)
	return true


## Baut ein Nahkampfteil. `role` entscheidet, wo der Socket sitzt: ein Griff
## traegt seinen Kopf an der Spitze, ein Kopf traegt seinen Griff am Fuss.
static func build_melee_part(part: Dictionary) -> Node3D:
	var id: String = String(part.get("id", ""))
	var role: String = String(part.get("role", "head"))
	var root := Node3D.new()
	root.name = "Part_%s" % id
	match id:
		"part_bat":
			_cyl(root, 0.026, 0.78, Vector3.ZERO, "wood")
			_cyl(root, 0.034, 0.14, Vector3(0.0, 0.36, 0.0), "wood")
			_box(root, Vector3(0.030, 0.090, 0.030), Vector3(0.0, -0.42, 0.0), "tape")
		"part_pipe":
			_cyl(root, 0.024, 0.90, Vector3.ZERO, "steel")
			_cyl(root, 0.030, 0.045, Vector3(0.0, 0.45, 0.0), "steel")
		"part_bottle":
			_cyl(root, 0.036, 0.19, Vector3(0.0, 0.0, -0.04), "glass", Vector3(PI * 0.5, 0.0, 0.0))
			_cyl(root, 0.015, 0.11, Vector3(0.0, 0.0, -0.18), "glass", Vector3(PI * 0.5, 0.0, 0.0))
		"part_mallet":
			_cyl(root, 0.020, 0.52, Vector3.ZERO, "wood")
			_box(root, Vector3(0.090, 0.090, 0.180), Vector3(0.0, 0.30, 0.0), "wood")
		"part_broom":
			_cyl(root, 0.014, 1.20, Vector3.ZERO, "wood")
			_box(root, Vector3(0.024, 0.110, 0.024), Vector3(0.0, -0.60, 0.0), "tape")
		"part_knife":
			if not _attach_part_glb(root, "res://assets/weapons/knife_sharp.glb", 0.28):
				_box(root, Vector3(0.010, 0.040, 0.180), Vector3(0.0, 0.0, -0.060), "steel")
				_box(root, Vector3(0.022, 0.026, 0.090), Vector3(0.0, 0.0, 0.070), "polymer")
		"part_machete":
			if not _attach_part_glb(root, "res://assets/weapons/knife_smooth.glb", 0.42):
				_box(root, Vector3(0.012, 0.055, 0.380), Vector3(0.0, 0.0, -0.150), "steel")
				_box(root, Vector3(0.026, 0.030, 0.120), Vector3(0.0, 0.0, 0.090), "polymer")
		"part_hatchet":
			if not _attach_part_glb(root, "res://assets/props/survival/Axe.glb", 0.34):
				_box(root, Vector3(0.014, 0.110, 0.075), Vector3(0.0, 0.0, -0.045), "steel")
				_box(root, Vector3(0.026, 0.026, 0.180), Vector3(0.0, 0.0, 0.060), "wood")
		"part_nails":
			_box(root, Vector3(0.100, 0.014, 0.170), Vector3.ZERO, "wood")
			for i in 4:
				_box(root, Vector3(0.006, 0.030, 0.006),
					Vector3(-0.036 + 0.024 * i, 0.014, -0.060 + 0.040 * i), "steel")
		"part_taser":
			_box(root, Vector3(0.048, 0.030, 0.100), Vector3.ZERO, "accent")
			_box(root, Vector3(0.006, 0.006, 0.030), Vector3(-0.012, 0.0, -0.060), "steel")
			_box(root, Vector3(0.006, 0.006, 0.030), Vector3(0.012, 0.0, -0.060), "steel")
		"part_grenade":
			if not _attach_part_glb(root, "res://assets/weapons/grenade.glb", 0.11):
				_cyl(root, 0.026, 0.070, Vector3.ZERO, "polymer", Vector3.ZERO)
				_box(root, Vector3(0.014, 0.020, 0.014), Vector3(0.0, 0.042, 0.0), "steel")
		"part_torch":
			if not _attach_part_glb(root, "res://assets/props/survival/Torch.glb", 0.16):
				_cyl(root, 0.016, 0.090, Vector3.ZERO, "metal_dark")
				_cyl(root, 0.018, 0.008, Vector3(0.0, 0.048, 0.0), "glass", Vector3.ZERO)
		"part_lasso":
			for i in 3:
				var ring := MeshInstance3D.new()
				var tor := TorusMesh.new()
				tor.inner_radius = 0.055
				tor.outer_radius = 0.075
				ring.mesh = tor
				ring.material_override = material("tape")
				ring.position = Vector3(0.0, float(i) * 0.024 - 0.024, 0.0)
				ring.rotation = Vector3(PI * 0.35, 0.0, float(i) * 0.15)
				root.add_child(ring)
		_:
			_box(root, Vector3(0.030, 0.030, 0.150), Vector3.ZERO, "metal_mid")
	var socket := Marker3D.new()
	if role == "handle":
		socket.name = "Socket_Head"
		socket.position = Vector3(0.0, _shaft_tip(id), 0.0)
	else:
		socket.name = "Socket_Grip"
		socket.position = Vector3(0.0, -0.05, 0.0)
	root.add_child(socket)
	root.set_meta(&"role", role)
	root.set_meta(&"socket", socket.name)
	return root


static func _shaft_tip(part_id: String) -> float:
	match part_id:
		"part_bat":
			return 0.40
		"part_pipe":
			return 0.47
		"part_mallet":
			return 0.27
		"part_broom":
			return 0.62
		_:
			return 0.30


## Setzt zwei Teile zu einer Kombiwaffe zusammen: der Kopf haengt am Kopf-
## Socket des Griffs, ein Klebeband-Ring deckt die Nahtstelle ab.
## Rueckgabe ist ein neues Node3D — die Eingangs-Nodes bleiben unberuehrt.
static func build_combo(handle: Dictionary, head: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Combo_%s_%s" % [String(head.get("id", "")), String(handle.get("id", ""))]
	var shaft: Node3D = build_melee_part(handle)
	root.add_child(shaft)
	var shaft_socket: Marker3D = shaft.get_node_or_null(NodePath(String(shaft.get_meta(&"socket", "Socket_Head"))))
	var head_node: Node3D = build_melee_part(head)
	if shaft_socket != null:
		shaft_socket.add_child(head_node)
		head_node.position = Vector3.ZERO
		# Eine Drehung, damit Klinge/Axt quer zur Stange steht — sonst steckt
		# das Messer in Verlaengerung des Griffes und sieht aus wie ein Speer,
		# auch wenn es ein Nagelbrett ist.
		head_node.rotation = Vector3(0.0, 0.0, PI * 0.5)
		var tape := _cyl(shaft_socket, 0.030, 0.045, Vector3.ZERO, "tape")
		tape.name = "Tape"
	else:
		root.add_child(head_node)
	return root


## Die Werkbank: Tisch, Platte, Schraubstock, Werkzeugwand.
## `Area3D` mit eigenem Layer, damit der Spieler sie mit E benutzen kann.
static func build_workbench() -> Node3D:
	var root := Node3D.new()
	root.name = "Workbench"
	_box(root, Vector3(1.60, 0.08, 0.80), Vector3(0.0, 0.92, 0.0), "bench")
	for sx: float in [-0.70, 0.70]:
		for sz: float in [-0.32, 0.32]:
			_box(root, Vector3(0.08, 0.88, 0.08), Vector3(sx, 0.44, sz), "bench")
	_box(root, Vector3(0.30, 0.10, 0.30), Vector3(-0.45, 1.02, 0.0), "steel")
	_box(root, Vector3(0.06, 0.34, 0.06), Vector3(-0.45, 1.20, 0.0), "steel")
	_box(root, Vector3(0.05, 0.60, 1.40), Vector3(0.0, 1.30, 0.62), "bench")
	for i in 4:
		_box(root, Vector3(0.03, 0.16, 0.05), Vector3(-0.30 + 0.20 * i, 1.25, 0.58), "metal_mid")
	return root


## Werkbank als benutzbares Objekt: `StaticBody3D` (Kollision) + `Area3D`
## (Interaktion) unter einem `Node3D`, damit `player_controller._try_interact()`
## sie ueber `on_interact()` erreicht.
static func build_workbench_station() -> Node3D:
	var root := Node3D.new()
	root.name = "SafehouseWorkbench"
	var visual: Node3D = build_workbench()
	root.add_child(visual)
	var body := StaticBody3D.new()
	body.name = "Body"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.60, 1.00, 0.80)
	shape.shape = box
	shape.position = Vector3(0.0, 0.50, 0.0)
	body.add_child(shape)
	root.add_child(body)
	var area := Area3D.new()
	area.name = "UseArea"
	var area_shape := CollisionShape3D.new()
	var area_box := BoxShape3D.new()
	area_box.size = Vector3(2.40, 2.00, 1.80)
	area_shape.shape = area_box
	area_shape.position = Vector3(0.0, 1.00, 0.0)
	area.add_child(area_shape)
	area.collision_layer = 1 << 6
	area.monitoring = false
	root.add_child(area)
	return root
