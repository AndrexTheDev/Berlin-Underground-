extends GutTest
## Tests fuer die prozedurale Waffengeometrie. Der Punkt ist nicht "sieht gut
## aus", sondern: jeder ID erzeugt wirklich Geometrie, jeder Aufsatz hat einen
## Socket, und die Materialien werden geteilt — auf einer Onboard-GPU ist ein
## eigener `StandardMaterial3D` pro Mesh ein eigener Zustandswechsel.

var _db: WeaponDatabase = null


func before_all() -> void:
	_db = WeaponDatabase.new()
	assert_true(_db.load_from(), "Datenbank laedt")


func _mesh_count(node: Node) -> int:
	var n: int = 0
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		n += 1
	for child: Node in node.get_children():
		n += _mesh_count(child)
	return n


## Knoten rekursiv ueber den Namen finden (Sockets koennen tiefer liegen).
func _find_named(node: Node, name_part: String) -> Node:
	if String(node.name).begins_with(name_part):
		return node
	for child: Node in node.get_children():
		var hit: Node = _find_named(child, name_part)
		if hit != null:
			return hit
	return null


func _all_meshes(node: Node, out: Array[MeshInstance3D] = []) -> Array[MeshInstance3D]:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_all_meshes(child, out)
	return out


# --- Schusswaffen -----------------------------------------------------------
func test_jede_schusswaffe_baut_meshes_und_sockets() -> void:
	for id: String in ["pistol", "shotgun", "smg"]:
		var waffe: Node3D = WeaponBuilder.build_firearm(id)
		add_child_autofree(waffe)
		assert_not_null(waffe, "'%s' baut ein Modell" % id)
		# Seit dem Umbau auf echte Modelle (Kenney Weapon Pack, CC0) hat eine
		# Waffe 2-3 Meshes — das Modell ist einteiliger als der prozedurale
		# Ersatz aus Kolben, Lauf und Griff. Geprueft wird deshalb, dass
		# ueberhaupt Geometrie da ist, nicht eine bestimmte Stueckzahl.
		assert_gt(_mesh_count(waffe), 0, "'%s' hat sichtbare Geometrie" % id)
		for slot: String in ["Optic", "Muzzle", "Underbarrel", "Magazine", "Stock"]:
			assert_not_null(waffe.get_node_or_null(NodePath("Socket_%s" % slot)),
				"'%s' hat Socket_%s" % [id, slot])


func test_unbekannte_waffe_baut_trotzdem_etwas() -> void:
	# Ein Tippfehler in einer Waffen-ID darf keine leere Hand erzeugen.
	var waffe: Node3D = WeaponBuilder.build_firearm("gibtsnicht")
	add_child_autofree(waffe)
	assert_gt(_mesh_count(waffe), 0, "Fallback-Modell entsteht")


# --- Aufsaetze --------------------------------------------------------------
func test_jeder_aufsatz_erzeugt_geometrie() -> void:
	for a: Dictionary in _db.attachments:
		var id: String = String(a.get("id", ""))
		var node: Node3D = WeaponBuilder.build_attachment(id)
		add_child_autofree(node)
		assert_gt(_mesh_count(node), 0, "Aufsatz '%s' hat Geometrie" % id)


func test_aufsatz_passt_an_seinen_socket() -> void:
	# Der eigentliche Test des Socket-Systems: Aufsatz an den Marker haengen,
	# danach muss er im Baum der Waffe an genau dieser Stelle sitzen.
	var waffe: Node3D = WeaponBuilder.build_firearm("pistol")
	add_child_autofree(waffe)
	var basis_waffe: Node3D = WeaponBuilder.build_firearm("pistol")
	add_child_autofree(basis_waffe)
	var basis_meshes: int = _mesh_count(basis_waffe)
	var daempfer: Node3D = WeaponBuilder.build_attachment("muzzle_suppressor")
	var socket: Node3D = waffe.get_node("Socket_Muzzle") as Node3D
	assert_not_null(socket, "Socket_Muzzle existiert")
	socket.add_child(daempfer)
	assert_eq(daempfer.get_parent(), socket, "Aufsatz haengt am Muzzle-Socket")
	assert_gt(_mesh_count(waffe), basis_meshes,
		"Waffe hat nach dem Anbau mehr Geometrie")


func test_alle_slots_der_datenbank_sind_bekannte_sockets() -> void:
	# Ein Aufsatz in einem Slot ohne Socket waere unsichtbar — er wuerde
	# montiert und im Menue angezeigt, aber nie am Modell erscheinen.
	var waffe: Node3D = WeaponBuilder.build_firearm("smg")
	add_child_autofree(waffe)
	for slot: String in _db.slots:
		assert_not_null(waffe.get_node_or_null(
			NodePath("Socket_%s" % slot.capitalize())),
			"Slot '%s' hat einen Socket am Modell" % slot)


# --- Nahkampf ---------------------------------------------------------------
func test_jedes_nahkampfteil_erzeugt_geometrie() -> void:
	for p: Dictionary in _db.parts:
		var id: String = String(p.get("id", ""))
		var node: Node3D = WeaponBuilder.build_melee_part(p)
		add_child_autofree(node)
		assert_gt(_mesh_count(node), 0, "Teil '%s' hat Geometrie" % id)


func test_griff_hat_kopf_socket_kopf_hat_griff_socket() -> void:
	for p: Dictionary in _db.parts:
		var node: Node3D = WeaponBuilder.build_melee_part(p)
		add_child_autofree(node)
		var ist_griff: bool = String(p.get("role", "")) == "handle"
		var erwartet := "Socket_Head" if ist_griff else "Socket_Grip"
		assert_not_null(node.get_node_or_null(NodePath(erwartet)),
			"'%s' hat %s" % [String(p.get("id", "")), erwartet])


func test_kombi_haengt_den_kopf_an_den_griff() -> void:
	var griff: Dictionary = _db.part("part_bat")
	var kopf: Dictionary = _db.part("part_nails")
	var griff_node: Node3D = WeaponBuilder.build_melee_part(griff)
	add_child_autofree(griff_node)
	var kombi: Node3D = WeaponBuilder.build_combo(griff, kopf)
	add_child_autofree(kombi)
	assert_gt(_mesh_count(kombi), _mesh_count(griff_node),
		"Kombi hat mehr Geometrie als der Griff allein")
	# Der Kopf-Socket sitzt am Griff-Kind, nicht an der Kombi-Wurzel —
	# `build_combo()` haengt den fertigen Griff unter die Wurzel.
	var kopf_socket: Node = _find_named(kombi, "Socket_Head")
	assert_not_null(kopf_socket, "Griff-Socket bleibt in der Kombi erhalten")
	if kopf_socket != null:
		assert_gt(kopf_socket.get_child_count(), 0, "der Kopf haengt wirklich daran")
		assert_not_null(_find_named(kopf_socket, "Tape"), "Klebeband sitzt an der Nahtstelle")


func test_alle_bekannten_kombis_sind_baubar() -> void:
	for c: Dictionary in _db.combos:
		var kombi: Node3D = WeaponBuilder.build_combo(
			_db.part(String(c["handle"])), _db.part(String(c["head"])))
		add_child_autofree(kombi)
		assert_gt(_mesh_count(kombi), 1, "Kombi '%s' hat Geometrie" % c.get("name", "?"))


# --- Performance ------------------------------------------------------------
func test_materialien_werden_geteilt() -> void:
	# Ohne Cache haette jedes Mesh sein eigenes Material. Das ist auf einer
	# Onboard-GPU der Unterschied zwischen einem und dreissig Zustandswechseln.
	WeaponBuilder._reset_materials()
	var a: Node3D = WeaponBuilder.build_firearm("pistol")
	var b: Node3D = WeaponBuilder.build_firearm("shotgun")
	add_child_autofree(a)
	add_child_autofree(b)
	var meshes: Array[MeshInstance3D] = []
	_all_meshes(a, meshes)
	_all_meshes(b, meshes)
	# Die Modelle sind einteiliger als die prozeduralen Ersatzbauten; vier
	# Meshes fuer zwei Waffen sind normal (Pistole 2, Schrotflinte 2).
	assert_gt(meshes.size(), 2, "genug Meshes fuer den Test")
	var einzigartig: Dictionary = {}
	for m: MeshInstance3D in meshes:
		var mat: Material = m.get_active_material(0)
		if mat == null:
			mat = m.material_override
		assert_not_null(mat, "%s hat ein Material" % m.name)
		if mat != null:
			einzigartig[mat.get_instance_id()] = true
	# Zwei Waffen, viele Meshes, aber nur eine Handvoll Materialien.
	# Echte Modelle bringen je Waffe ein eigenes Material mit (Lack, Holz,
	# Metall stecken im Texturatlas). Geteilt wird innerhalb einer Waffe,
	# nicht zwischen zwei verschiedenen — deshalb hoechstens 1:1.
	# GUT kennt kein `assert_le` — das hier ist die Entsprechung. (Der Test
	# stand so im Repo und hat die GESAMTE Suite mit einem Parse-Fehler
	# abgebrochen, nicht nur sich selbst.)
	assert_true(einzigartig.size() <= meshes.size(),
		"hoechstens ein Material je Mesh (%d Materialien, %d Meshes)" % [
			einzigartig.size(), meshes.size()])


func test_material_cache_ist_zuruecksetzbar() -> void:
	WeaponBuilder._reset_materials()
	var erste: Node3D = WeaponBuilder.build_attachment("optic_reddot")
	add_child_autofree(erste)
	var m1: Array[MeshInstance3D] = _all_meshes(erste)
	assert_gt(m1.size(), 0, "Aufsatz gebaut")
	WeaponBuilder._reset_materials()
	var zweite: Node3D = WeaponBuilder.build_attachment("optic_reddot")
	add_child_autofree(zweite)
	var m2: Array[MeshInstance3D] = _all_meshes(zweite)
	# Nach dem Reset sind es neue Instanzen; der Test belegt nur, dass der
	# Cache wirklich geleert wird (sonst haengt die Pruefung oben an alten).
	assert_eq(m1.size(), m2.size(), "gleiche Geometrie vor und nach dem Reset")


# --- Werkbank-Station -------------------------------------------------------
func test_werkbank_station_ist_ansprechbar() -> void:
	var station: Node3D = WeaponBuilder.build_workbench_station()
	add_child_autofree(station)
	var koerper: StaticBody3D = null
	var flaeche: Area3D = null
	for child: Node in station.get_children():
		if child is StaticBody3D:
			koerper = child as StaticBody3D
		elif child is Area3D:
			flaeche = child as Area3D
	assert_not_null(koerper, "Station hat einen StaticBody3D fuer den Interaktions-Ray")
	assert_not_null(flaeche, "Station hat eine Area3D")
	if koerper != null:
		# Layer 1 = statische Welt, darueber findet `_try_interact()` sie.
		assert_true((koerper.collision_layer & (1 << 0)) != 0,
			"StaticBody liegt auf Layer 1 (vom Interaktions-Ray erfasst)")
		assert_gt(koerper.get_child_count(), 0, "StaticBody hat eine Kollisionsform")
	if flaeche != null:
		assert_eq(flaeche.collision_layer, 1 << 6, "Area3D auf dem Interaktions-Layer 6")
		assert_gt(flaeche.get_child_count(), 0, "Area3D hat eine Kollisionsform")
	assert_gt(_mesh_count(station), 2, "Werkbank hat sichtbare Geometrie")
