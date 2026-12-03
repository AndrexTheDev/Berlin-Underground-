extends GutTest
## Abnahme-Test: die gebackenen Chunks muessen echte PBR-Texturen tragen.
##
## Hintergrund: bis zum Textur-Umbau schrieb tools/build_chunks.py nur
## baseColorFactor. Ein Bake "mit Texturen" sah dann im Log korrekt aus, der
## Render zeigte aber einfarbige Kisten. Dieser Test prueft die Kette
## GLB -> Godot-Import -> StandardMaterial3D, damit das nicht still zurueckfaellt.

const ChunkAssets := preload("res://tests/chunk_assets.gd")
const CHUNK_DIR: String = "res://worlds/chunks"
const SAMPLE_CHUNKS: Array[String] = ["chunk_0_0.glb", "chunk_4_4.glb", "chunk_9_9.glb"]


func _load_chunk(file: String) -> Node:
	var path: String = CHUNK_DIR + "/" + file
	if not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = load(path)
	if packed == null:
		return null
	return packed.instantiate()


func _collect_meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			out.append(node as MeshInstance3D)
	return out


func test_chunks_exist_and_load() -> void:
	if not ChunkAssets.ready(self):
		return
	for file in SAMPLE_CHUNKS:
		var root: Node = _load_chunk(file)
		assert_not_null(root, "%s laedt als PackedScene" % file)
		if root != null:
			root.free()


func test_meshes_have_uv_and_tangent_attributes() -> void:
	if not ChunkAssets.ready(self):
		return
	# Ohne TEXCOORD_0 kann keine Textur haften, ohne TANGENT muss der Loader
	# Tangenten raten (bei achsenparallelen Boxen sichtbar falsch).
	var root: Node = _load_chunk("chunk_4_4.glb")
	assert_not_null(root, "chunk_4_4.glb vorhanden")
	if root == null:
		return
	var meshes: Array[MeshInstance3D] = _collect_meshes(root)
	assert_gt(meshes.size(), 0, "Chunk enthaelt Meshes")
	var checked: int = 0
	for mi in meshes:
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		if arrays.size() <= Mesh.ARRAY_TEX_UV:
			continue
		checked += 1
		assert_not_null(arrays[Mesh.ARRAY_TEX_UV],
			"%s hat TEXCOORD_0" % mi.name)
		assert_not_null(arrays[Mesh.ARRAY_TANGENT],
			"%s hat TANGENT" % mi.name)
	assert_gt(checked, 0, "mindestens ein Mesh mit UVs geprueft")
	root.free()


func test_materials_carry_albedo_and_normal_texture() -> void:
	if not ChunkAssets.ready(self):
		return
	var total: int = 0
	var with_albedo: int = 0
	var with_normal: int = 0
	var sizes: Dictionary = {}
	for file in SAMPLE_CHUNKS:
		var root: Node = _load_chunk(file)
		assert_not_null(root, "%s geladen" % file)
		if root == null:
			continue
		for mi in _collect_meshes(root):
			if mi.mesh.get_surface_count() == 0:
				continue
			var mat: Material = mi.mesh.surface_get_material(0)
			total += 1
			if not (mat is StandardMaterial3D):
				continue
			var sm: StandardMaterial3D = mat as StandardMaterial3D
			if sm.albedo_texture != null:
				with_albedo += 1
				sizes[sm.albedo_texture.get_width()] = true
			if sm.normal_enabled and sm.normal_texture != null:
				with_normal += 1
		root.free()
	assert_gt(total, 0, "Meshes mit Material gefunden")
	assert_eq(with_albedo, total, "jedes Mesh hat eine Albedo-Textur")
	assert_eq(with_normal, total, "jedes Mesh hat eine Normalmap")
	assert_eq(sizes.keys(), [512], "Texturen sind 512 px breit")
