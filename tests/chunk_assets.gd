extends RefCounted
## Gemeinsamer Helfer: Tests, die gebackene Chunks brauchen.
##
## Die GLBs unter `worlds/chunks/` sind **erzeugte Assets** und stehen deshalb
## in `.gitignore` (siehe SETUP.md). In einem frischen Checkout existieren sie
## nicht — dann sind diese Tests nicht „rot", sondern **nicht lauffähig**, und
## `pending()` ist die ehrliche Antwort: der Test wurde registriert, aber nicht
## ausgeführt. Ein stilles `return` würde einen grünen Test vortäuschen.
##
## Lokal backen:
##   build/toolchain/py/venv/bin/python tools/build_chunks.py \
##       --out worlds/chunks --chunks 10

const CHUNK_DIR := "res://worlds/chunks/"


## Liegt der gebackene Chunk im Checkout?
static func chunk_exists(file: String) -> bool:
	return ResourceLoader.exists(CHUNK_DIR + file)


## Prüft, ob die gebackenen Chunks bereitstehen. Ist das nicht der Fall, wird
## `pending()` aufgerufen und `false` zurückgegeben — der Aufrufer bricht dann
## mit `if not ChunkAssets.ready(self, "...") : return` ab.
static func ready(test: Node, was: String = "") -> bool:
	if FileAccess.file_exists(CHUNK_DIR + "chunk_0_0.glb") \
			or FileAccess.file_exists(CHUNK_DIR + "chunk_0_0.tscn"):
		return true
	var hint: String = "" if was.is_empty() else " (%s)" % was
	test.pending("gebackene Chunks fehlen — erst "
		+ "`tools/build_chunks.py --out worlds/chunks --chunks 10` laufen lassen"
		+ hint)
	return false


## Lädt einen gebackenen Chunk als Szene, oder null.
static func load_chunk(file: String) -> Node3D:
	var path: String = CHUNK_DIR + file
	if not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = load(path)
	if packed == null:
		return null
	return packed.instantiate() as Node3D
