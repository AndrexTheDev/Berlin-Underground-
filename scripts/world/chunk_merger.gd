class_name ChunkMerger
extends RefCounted
## Fasst die Einzelmeshes eines gebackenen GLB-Chunks zu je EINEM Mesh zusammen.
##
## Ausgangslage, gemessen im laufenden Spiel nach 4 s: 126 sichtbare
## `MeshInstance3D`, davon 77 einzelne Gebaeude (`B_altbau_*`, `B_klinker_*`,
## `B_beton_*`). Die prozeduralen Chunks erzeugen ihre Gebaeude als MultiMesh,
## die gebackenen GLB-Chunks kommen dagegen mit einer MeshInstance3D pro
## Gebaeude aus dem Export. Genau dafuer ist der Static Mesh Merger da: aus N
## Einzelmeshes wird 1 pro Material.
##
## Was das NICHT anfasst:
##  * Kollision. Die laeuft ueber `ChunkCollision.attach()` und arbeitet mit
##    eigenen StaticBodies/BoxShapes — unabhaengig von den Mesh-Knoten. Der
##    bestehende Kollisionstest bleibt damit gueltig.
##  * Knoten mit Kindern (LOD-Stufen, Animationen, Skripte). Ein Gebaeude mit
##    eigener LOD-Kette wird uebersprungen, weil beim Zusammenfassen nur die
##    Geometrie der Wurzel erhalten bliebe.
##
## Bewusster Verzicht: der Merger gruppiert die Flaechen selbst nach Material,
## hier wird nur aufgerufen und der Knoten ersetzt.

## Ab so vielen Meshes lohnt sich das Zusammenfassen. Darunter kostet das
## Umschreiben mehr als die gesparten Draw Calls.
const MIN_MESHES: int = 8

## Das Addon bringt kein `class_name` mit, deshalb per Pfad laden.
const MERGE_UTILS: GDScript = preload("res://addons/static_mesh_merger/merge_utils.gd")


## Fasst alle geeigneten Meshes unter `root` zusammen. Rueckgabe:
## {meshes_before, meshes_after, merged, skipped}.
static func merge_chunk(root: Node3D) -> Dictionary:
	var result := {"meshes_before": 0, "meshes_after": 0, "merged": 0, "skipped": 0}
	if root == null or not is_instance_valid(root):
		return result
	# Erst sperren, dann sammeln: `find_children` liefert ein Kind-Mesh als
	# eigenen Treffer. Ohne Sperre des GANZEN Teilbaums wurde die Geometrie
	# eines Kinds mitverschmolzen, obwohl der Elternknoten als "nicht mergebar"
	# galt (gemessen: 10 statt 9 zusammengefasst, das Kind war weg).
	var blocked: Dictionary = {}
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or _is_mergeable(mi):
			continue
		for sub: Node in mi.find_children("*", "MeshInstance3D", true, false):
			blocked[sub.get_instance_id()] = true
		blocked[mi.get_instance_id()] = true
	var candidates: Array[MeshInstance3D] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		result["meshes_before"] = int(result["meshes_before"]) + 1
		if blocked.has(mi.get_instance_id()):
			result["skipped"] = int(result["skipped"]) + 1
		else:
			candidates.append(mi)
	if candidates.size() < MIN_MESHES:
		result["meshes_after"] = result["meshes_before"]
		return result
	var merged_mesh: ArrayMesh = MERGE_UTILS.merge_multiple_meshes(candidates)
	if merged_mesh == null or merged_mesh.get_surface_count() == 0:
		result["meshes_after"] = result["meshes_before"]
		return result
	var holder := MeshInstance3D.new()
	holder.name = "ChunkMerged"
	holder.mesh = merged_mesh
	# Der Merger backt die WELTtransformen in die Vertices. Der Halter haengt
	# aber unter dem Chunk-Knoten, der selbst eine Position traegt — ohne
	# Gegenrechnung landet die Geometrie um die Chunkposition verschoben im
	# Raum (bis zu 750 m, das waere ein sichtbarer Sprung). Deshalb die inverse
	# Welttransform des Chunk-Knotens als lokale Transform.
	holder.transform = root.global_transform.affine_inverse()
	for mi: MeshInstance3D in candidates:
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	root.add_child(holder)
	result["merged"] = candidates.size()
	result["meshes_after"] = int(result["meshes_before"]) - candidates.size() + 1
	return result


## Darf dieses Mesh mit den anderen verschmolzen werden?
static func _is_mergeable(mi: MeshInstance3D) -> bool:
	# Kinder bedeuten eigene LOD-Kette oder angehaengte Effekte: dann bliebe
	# beim Zusammenfassen nur die Wurzelgeometrie uebrig.
	if mi.get_child_count() > 0:
		return false
	if not mi.visible:
		return false
	# Ein Skript auf dem Mesh heisst, dass jemand es animiert oder austauscht.
	if mi.get_script() != null:
		return false
	return true
