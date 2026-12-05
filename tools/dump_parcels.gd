extends Node
## Debug-Helfer: dumpt die Laufzeit-Parzellen als JSON, damit man sie mit
## tools/build_chunks.py vergleichen kann. Aufruf über eine Szene, weil
## Autoloads in `-s script.gd` nicht global sind.

func _ready() -> void:
	# Kein fuehrender Unterstrich mehr: `gdlint` lehnt doppelte Unterstriche als
	# Variablennamen ab (function-variable-name).
	var wb: Node = get_node("/root/WorldBuilder")
	var out := {}
	var count := 0
	for cx in wb.GRID_DIM:
		for cy in wb.GRID_DIM:
			var arr: Array = []
			for p in wb.get_parcels(cx, cy):
				arr.append({
					"x": snappedf(p["center"].x, 0.0001),
					"z": snappedf(p["center"].z, 0.0001),
					"w": snappedf(p["size"].x, 0.0001),
					"d": snappedf(p["size"].y, 0.0001),
					"h": snappedf(p["height"], 0.0001),
					"s": String(p["style"]),
				})
			count += arr.size()
			out["%d_%d" % [cx, cy]] = arr
	var f := FileAccess.open("res://build/parcels_gd.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "", false, true))
	f.close()
	print("GD_PARCELS_WRITTEN ", count)
	get_tree().quit()
