class_name TransitNetworkDataLoader
extends RefCounted
## Laedt und validiert die Transitnetz-Daten aus einer Projektdatei.


static func load_data(data_path: String) -> Dictionary:
	if not ResourceLoader.exists(data_path):
		return {}
	var file := FileAccess.open(data_path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}
